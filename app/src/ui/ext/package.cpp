// Wisp: extension packages (ui/ext/package.h).
//
// A .crx starts with "Cr24": CRX2 = version 2, the public key and signature lengths, the key, the
// signature, then the zip; CRX3 = version 3, a header length, a CrxFileHeader (protobuf), then the
// zip. The extension id is the first 16 bytes of the SHA-256 of the public key, each nibble written as
// 'a'..'p' (CRX3 carries it ready in signed_header_data.crx_id). Opera's .nex is a CRX; Firefox's .xpi
// and a plain .zip are the zip alone. The zip is read through its central directory (stored and
// deflated entries); names that would leave the folder are refused.
#include "package.h"

#include "../../common/wisp.h"

#include <cerrno>
#include <cstdio>
#include <cstring>
#include <openssl/sha.h>
#include <sys/stat.h>
#include <zlib.h>

namespace wisp::ext {
namespace {

bool read_file(const std::string &path, std::vector<unsigned char> &data)
{
    FILE *f = fopen(path.c_str(), "rb");
    if (!f)
        return false;
    fseek(f, 0, SEEK_END);
    const long size = ftell(f);
    fseek(f, 0, SEEK_SET);
    if (size <= 0 || size > (256L << 20)) {
        fclose(f);
        return false;
    }
    data.resize(static_cast<size_t>(size));
    const bool ok = fread(data.data(), 1, data.size(), f) == data.size();
    fclose(f);
    return ok;
}

uint16_t le16(const unsigned char *p) { return static_cast<uint16_t>(p[0] | p[1] << 8); }
uint32_t le32(const unsigned char *p) { return p[0] | p[1] << 8 | p[2] << 16 | static_cast<uint32_t>(p[3]) << 24; }

std::string id_from_hash(const unsigned char *hash16)
{
    std::string id;
    for (int i = 0; i < 16; i++) {
        id += static_cast<char>('a' + (hash16[i] >> 4));
        id += static_cast<char>('a' + (hash16[i] & 15));
    }
    return id;
}

// Bounded protobuf varint parsing: reject overflow and incomplete fields.
bool read_varint(const unsigned char *&p, const unsigned char *end, uint64_t &value)
{
    value = 0;
    for (unsigned shift = 0; shift < 64 && p < end; shift += 7) {
        const unsigned char b = *p++;
        if (shift == 63 && b > 1)
            return false;
        value |= static_cast<uint64_t>(b & 0x7f) << shift;
        if (!(b & 0x80))
            return true;
    }
    return false;
}

const unsigned char *proto_field(const unsigned char *p, const unsigned char *end, uint64_t field, size_t &len)
{
    while (p < end) {
        uint64_t key = 0, value = 0;
        if (!read_varint(p, end, key) || !(key >> 3))
            return nullptr;
        switch (key & 7) {
        case 0:
            if (!read_varint(p, end, value)) return nullptr;
            break;
        case 2:
            if (!read_varint(p, end, value) || value > static_cast<uint64_t>(end - p))
                return nullptr;
            if ((key >> 3) == field) {
                len = static_cast<size_t>(value);
                return p;
            }
            p += static_cast<size_t>(value);
            break;
        case 5:
        case 1: {
            const size_t count = (key & 7) == 5 ? 4 : 8;
            if (static_cast<size_t>(end - p) < count) return nullptr;
            p += count;
            break;
        }
        default:
            return nullptr;
        }
    }
    return nullptr;
}

bool make_dirs(const std::string &path)
{
    for (size_t i = 1; i <= path.size(); i++) {
        if (i == path.size() || path[i] == '/') {
            const std::string part = path.substr(0, i);
            if (mkdir(part.c_str(), 0777) && errno != EEXIST)
                return false;
        }
    }
    return true;
}

bool safe_name(const std::string &name)
{
    if (name.empty() || name[0] == '/' || name.find('\0') != std::string::npos || name.find('\\') != std::string::npos)
        return false;
    size_t start = 0;
    while (start <= name.size()) {
        const size_t slash = name.find('/', start);
        const std::string part = name.substr(start, slash == std::string::npos ? std::string::npos : slash - start);
        if (part == "..")
            return false;
        if (slash == std::string::npos)
            break;
        start = slash + 1;
    }
    return true;
}

} // namespace

std::string extension_id_from_bytes(const std::vector<unsigned char> &bytes)
{
    unsigned char hash[SHA256_DIGEST_LENGTH];
    SHA256(bytes.data(), bytes.size(), hash);
    return id_from_hash(hash);
}

Unpacked unpack_package(const std::string &path, const std::string &folder)
{
    Unpacked result;
    std::vector<unsigned char> data;
    if (!read_file(path, data)) {
        result.error = "the package could not be read";
        return result;
    }
    size_t zip = 0;
    if (data.size() >= 16 && !memcmp(data.data(), "Cr24", 4)) {
        const uint32_t version = le32(&data[4]);
        if (version == 2) {
            const uint32_t key = le32(&data[8]), sig = le32(&data[12]);
            zip = 16 + static_cast<size_t>(key) + sig;
            if (zip > data.size()) {
                result.error = "a broken CRX2 header";
                return result;
            }
            result.crx_id = extension_id_from_bytes(std::vector<unsigned char>(data.begin() + 16, data.begin() + 16 + key));
        } else if (version == 3) {
            const uint32_t header = le32(&data[8]);
            zip = 12 + static_cast<size_t>(header);
            if (zip > data.size()) {
                result.error = "a broken CRX3 header";
                return result;
            }
            // CrxFileHeader.signed_header_data (10000) -> SignedData.crx_id (1): 16 bytes
            size_t len = 0;
            const unsigned char *signed_data = proto_field(&data[12], &data[12] + header, 10000, len);
            size_t id_len = 0;
            const unsigned char *id = signed_data ? proto_field(signed_data, signed_data + len, 1, id_len) : nullptr;
            if (id && id_len == 16)
                result.crx_id = id_from_hash(id);
        } else {
            result.error = "an unknown CRX version (" + std::to_string(version) + ")";
            return result;
        }
    }

    // the zip's end of central directory, from the end
    const unsigned char *base = data.data() + zip;
    const size_t size = data.size() - zip;
    size_t eocd = std::string::npos;
    for (size_t i = size >= 22 ? size - 22 : 0; i + 22 <= size; i--) {
        if (le32(base + i) == 0x06054b50 && le16(base + i + 20) == size - i - 22) {
            eocd = i;
            break;
        }
        if (i == 0 || size - i > 65557)
            break;
    }
    if (eocd == std::string::npos) {
        result.error = "not a zip archive";
        return result;
    }
    const uint16_t count = le16(base + eocd + 10);
    size_t dir = le32(base + eocd + 16);
    const size_t dir_size = le32(base + eocd + 12);
    if (le16(base + eocd + 4) || le16(base + eocd + 6) || le16(base + eocd + 8) != count || dir > eocd || dir_size > eocd - dir) {
        result.error = "a broken zip directory";
        return result;
    }
    const size_t dir_end = dir + dir_size;
    if (!make_dirs(folder)) {
        result.error = "the folder " + folder + " could not be made";
        return result;
    }
    for (uint16_t n = 0; n < count; n++) {
        if (dir > dir_end || dir_end - dir < 46 || le32(base + dir) != 0x02014b50) {
            result.error = "a broken zip directory";
            return result;
        }
        if (le16(base + dir + 8) & 1) {
            result.error = "encrypted extension entries are unsupported";
            return result;
        }
        const uint16_t method = le16(base + dir + 10);
        const uint32_t expected_crc = le32(base + dir + 16);
        const uint32_t packed = le32(base + dir + 20), plain = le32(base + dir + 24);
        const uint16_t name_len = le16(base + dir + 28), extra_len = le16(base + dir + 30), comment_len = le16(base + dir + 32);
        const uint32_t local = le32(base + dir + 42);
        const size_t entry_size = 46 + static_cast<size_t>(name_len) + extra_len + comment_len;
        if (entry_size > dir_end - dir) {
            result.error = "a truncated zip directory entry";
            return result;
        }
        const std::string name(reinterpret_cast<const char *>(base + dir + 46), name_len);
        dir += entry_size;
        if (!safe_name(name)) {
            result.error = "a file name that leaves the folder: " + name;
            return result;
        }
        const std::string out = folder + "/" + name;
        if (name.back() == '/') {
            if (!make_dirs(out.substr(0, out.size() - 1))) {
                result.error = "could not create " + out;
                return result;
            }
            continue;
        }
        const size_t slash = out.find_last_of('/');
        if (!make_dirs(out.substr(0, slash))) {
            result.error = "could not create the parent folder: " + out;
            return result;
        }
        if (local + 30 > size || le32(base + local) != 0x04034b50) {
            result.error = "a broken zip entry: " + name;
            return result;
        }
        const size_t start = local + 30 + le16(base + local + 26) + le16(base + local + 28);
        if (start + packed > size) {
            result.error = "a truncated zip entry: " + name;
            return result;
        }
        // Bound the allocation before trusting the archive's declared uncompressed size.
        if (plain > (128u << 20) || result.bytes > (256u << 20) - plain) {
            result.error = "an extension exceeds the extraction size limit: " + name;
            return result;
        }
        std::vector<unsigned char> content(plain);
        if (method == 0) {
            if (packed != plain) {
                result.error = "a damaged stored zip entry: " + name;
                return result;
            }
            if (plain)
                memcpy(content.data(), base + start, plain);
        } else if (method == 8) {
            z_stream z {};
            if (inflateInit2(&z, -MAX_WBITS) != Z_OK) {
                result.error = "zlib";
                return result;
            }
            z.next_in = const_cast<unsigned char *>(base + start);
            z.avail_in = packed;
            // A valid empty DEFLATE stream still needs a non-null output buffer and space.
            // Do not skip validation or synthesize content: AdGuard ships empty redirect resources.
            unsigned char dummy = 0;
            z.next_out = plain ? content.data() : &dummy;
            z.avail_out = plain ? plain : 1;
            const int ret = inflate(&z, Z_FINISH);
            const bool valid = ret == Z_STREAM_END && z.total_out == plain && z.total_in == packed;
            inflateEnd(&z);
            if (!valid) {
                result.error = "a damaged zip entry: " + name;
                return result;
            }
        } else {
            result.error = "an unsupported compression in " + name;
            return result;
        }
        uLong actual_crc = crc32(0L, Z_NULL, 0);
        if (plain)
            actual_crc = crc32(actual_crc, content.data(), plain);
        if (actual_crc != expected_crc) {
            result.error = "a zip entry failed its CRC32 check: " + name;
            return result;
        }
        FILE *f = fopen(out.c_str(), "wb");
        if (!f || (plain && fwrite(content.data(), 1, plain, f) != plain)) {
            if (f)
                fclose(f);
            result.error = "could not write " + out;
            return result;
        }
        if (fclose(f) != 0) {
            result.error = "could not finish writing " + out;
            return result;
        }
        result.files++;
        result.bytes += plain;
    }
    result.ok = true;
    return result;
}

} // namespace wisp::ext
