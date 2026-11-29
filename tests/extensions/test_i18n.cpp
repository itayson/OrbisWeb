#include "../../app/src/ui/i18n.h"
#include <cassert>
#include <cstring>
#include <iostream>

static const char *language = "pt-BR";
const char *wisp_setting(const char *key, const char *fallback)
{
    return std::strcmp(key, "ui_language") == 0 ? language : fallback;
}
int main()
{
    using wisp::i18n::tr;
    assert(std::strcmp(tr("Settings"), "Configurações") == 0);
    assert(std::strcmp(tr("Record browsing history"), "Registrar histórico de navegação") == 0);
    assert(std::strcmp(tr("Unknown string"), "Unknown string") == 0);
    language = "en";
    assert(std::strcmp(tr("Settings"), "Settings") == 0);
    assert(std::strcmp(tr("Record browsing history"), "Record browsing history") == 0);
    std::cout << "PASS pt-BR catalog, English and missing-key fallback\n";
}
