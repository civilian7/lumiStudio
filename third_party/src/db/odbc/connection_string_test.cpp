/* What BuildOdbcConnStr gives each ODBC driver about encryption, and what EncryptionAdvice says of a failure. No server
   and no ODBC driver is needed, so the drivers this computer does not have are here too. Built and run by
   tests\db\odbc_connection_string.py. Prints one "ok ..." or "FAIL ..." line per check. */
#include "lumiodbc.h"
#include "lumiodbc_internal.h"
#include <cstdio>

static int g_failures = 0;

static void Check(bool ACondition, const std::string& AName, const std::wstring& ADetail)
{
    if (ACondition)
        printf("ok %s\n", AName.c_str());
    else
    {
        printf("FAIL %s (%s)\n", AName.c_str(), WideToUtf8(ADetail.c_str()).c_str());
        ++g_failures;
    }
}

static bool Contains(const std::wstring& AText, const wchar_t* APart)
{
    return AText.find(APart) != std::wstring::npos;
}

static std::wstring StringOf(const std::string& AOptions, URIParams& AParams, SqlServerDriver& ADriver)
{
    std::wstring LAddress = L"odbc://tester:x@127.0.0.1:1433/base" + Utf8ToWide(AOptions.c_str());
    ParseURI(LAddress.c_str(), AParams);
    return BuildOdbcConnStr(AParams, ADriver);
}

/* AExpected: the end of the connection string, from Encrypt on; empty = it has neither attribute */
static void CheckString(const std::string& AOptions, const wchar_t* AExpected)
{
    URIParams LParams;
    SqlServerDriver LDriver = SQLSERVER_NONE;
    std::wstring LText = StringOf(AOptions, LParams, LDriver);
    size_t LAt = LText.find(L"Encrypt=");
    if (LAt == std::wstring::npos)
        LAt = LText.find(L"TrustServerCertificate=");
    std::wstring LEnd = LAt == std::wstring::npos ? L"" : LText.substr(LAt);
    Check(LEnd == AExpected, "connection string: " + AOptions, LText);
}

static std::wstring AdviceOf(const std::string& AOptions, unsigned int ANativeError, const wchar_t* AMessage)
{
    URIParams LParams;
    SqlServerDriver LDriver = SQLSERVER_NONE;
    StringOf(AOptions, LParams, LDriver);
    return EncryptionAdvice(LParams, LDriver, static_cast<int>(ANativeError), AMessage);
}

int main()
{
    /* SQL Server, the address silent: encrypted, the certificate checked, whichever driver */
    CheckString("?driver=ODBC+Driver+18+for+SQL+Server", L"Encrypt=yes;TrustServerCertificate=no;");
    CheckString("?driver=ODBC+Driver+17+for+SQL+Server", L"Encrypt=yes;TrustServerCertificate=no;");
    CheckString("?driver=odbc%20driver%2017%20for%20sql%20server", L"Encrypt=yes;TrustServerCertificate=no;");
    CheckString("?driver=SQL+Server+Native+Client+11.0", L"Encrypt=yes;TrustServerCertificate=no;");
    /* the one in Windows does not know TrustServerCertificate */
    CheckString("?driver=SQL+Server", L"Encrypt=yes;");
    CheckString("?driver=ODBC+Driver+17+for+SQL+Server&encrypt=", L"Encrypt=yes;TrustServerCertificate=no;");

    /* what the address says stands, in letters of either case */
    CheckString("?driver=ODBC+Driver+17+for+SQL+Server&encrypt=no", L"Encrypt=no;TrustServerCertificate=no;");
    CheckString("?driver=ODBC+Driver+18+for+SQL+Server&Encrypt=no", L"Encrypt=no;TrustServerCertificate=no;");
    CheckString("?driver=ODBC+Driver+18+for+SQL+Server&encrypt=strict", L"Encrypt=strict;TrustServerCertificate=no;");
    CheckString("?driver=ODBC+Driver+17+for+SQL+Server&trustservercertificate=yes",
        L"Encrypt=yes;TrustServerCertificate=yes;");
    CheckString("?driver=ODBC+Driver+18+for+SQL+Server&TrustServerCertificate=yes",
        L"Encrypt=yes;TrustServerCertificate=yes;");
    CheckString("?driver=SQL+Server&encrypt=no", L"Encrypt=no;");

    /* no driver named: one of Microsoft's, whichever is installed here */
    {
        URIParams LParams;
        SqlServerDriver LDriver = SQLSERVER_NONE;
        std::wstring LText = StringOf("", LParams, LDriver);
        Check(LDriver != SQLSERVER_NONE && Contains(LText, L";Encrypt=yes;") &&
            Contains(LText, L"TrustServerCertificate=no;") == (LDriver == SQLSERVER_MODERN),
            "connection string: no driver named", LText);
    }

    /* a DSN and the drivers of others: nothing the address does not have */
    CheckString("?dsn=Accounts", L"");
    CheckString("?dsn=Accounts&encrypt=yes", L"Encrypt=yes;");
    CheckString("?driver=MySQL+ODBC+8.0+Unicode+Driver", L"");
    CheckString("?driver=Microsoft+Access+Driver+(*.mdb,+*.accdb)", L"");
    CheckString("?driver=Devart+ODBC+Driver+for+SQL+Server", L"");
    CheckString("?driver=FreeTDS", L"");
    CheckString("?driver=FreeTDS&application_name=erp", L"");
    CheckString("?driver=SQL+Server&encrypt=no&application_name=erp%2F1.2%40PC", L"Encrypt=no;APP=erp/1.2@PC;");
    CheckString("?driver=SQL+Server&encrypt=no&application_name=a%3BUID%3Dsa%7D", L"Encrypt=no;APP={a;UID=sa}}};");

    /* what to do about a failure */
    const std::string LModern = "?driver=ODBC+Driver+18+for+SQL+Server";
    std::wstring LAdvice = AdviceOf(LModern, 0x80090325u, L"untrusted");
    Check(Contains(LAdvice, L"trustservercertificate=yes") && Contains(LAdvice, L"encrypt=no") &&
        Contains(LAdvice, L"0.5.0"), "advice: a self-signed certificate", LAdvice);
    LAdvice = AdviceOf(LModern + "&encrypt=yes", 0x80090325u, L"untrusted");
    Check(Contains(LAdvice, L"trustservercertificate=yes") && !Contains(LAdvice, L"0.5.0"),
        "advice: a self-signed certificate, encrypt=yes written", LAdvice);
    LAdvice = AdviceOf(LModern + "&encrypt=no", 0x80090325u, L"untrusted");
    Check(Contains(LAdvice, L"trustservercertificate=yes") && !Contains(LAdvice, L"encrypt=no"),
        "advice: the server forces the encryption: encrypt=no is no way out", LAdvice);
    LAdvice = AdviceOf(LModern, 0x80090322u, L"principal");
    Check(Contains(LAdvice, L"by the name the certificate gives"), "advice: a certificate of another name", LAdvice);
    LAdvice = AdviceOf(LModern, 20, L"not supported");
    Check(Contains(LAdvice, L"encrypt=no") && Contains(LAdvice, L"0.5.0"), "advice: a server without encryption", LAdvice);
    LAdvice = AdviceOf("?driver=SQL+Server", 18, L"[DBNETLIB]SSL");
    Check(Contains(LAdvice, L"install Microsoft ODBC Driver 18") && Contains(LAdvice, L"encrypt=no"),
        "advice: the old driver", LAdvice);
    LAdvice = AdviceOf(LModern, 18456, L"Login failed");
    Check(LAdvice.empty(), "advice: none for a failed login", LAdvice);
    LAdvice = AdviceOf("?driver=MySQL+ODBC+8.0+Unicode+Driver", 20, L"another matter");
    Check(LAdvice.empty(), "advice: none for another database's error 20", LAdvice);

    return g_failures > 0 ? 1 : 0;
}
