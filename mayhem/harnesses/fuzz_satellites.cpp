// Satellites::parseDataFile: the public static that reads the orbital element files the
// Satellites plugin downloads from CelesTrak/Space-Track or the user imports (TLE three-line
// sets or CelesTrak CSV; Satellites.cpp updateFromFiles / saveDownloadedUpdate). It takes an
// open QFile, so each input is written to one per-process scratch file (truncated per input)
// and parsed into a fresh TleDataHash, as testSatellites.cpp does.
#include "fuzz_common.hpp"
#include "Satellites.hpp"
#include <QByteArray>
#include <QDir>
#include <QFile>
#include <QString>
#include <cstdlib>
#include <unistd.h>

static QString g_path;

extern "C" int LLVMFuzzerInitialize(int* argc, char*** argv)
{
	stelFuzzInit(argc, argv);
	const char* tmp = getenv("TMPDIR");
	QByteArray tmpl = QByteArray(tmp && *tmp ? tmp : "/tmp") + "/stelsat-XXXXXX";
	int fd = mkstemp(tmpl.data());
	if (fd < 0)
		abort();
	close(fd);
	g_path = QString::fromLocal8Bit(tmpl);
	return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
	{
		QFile w(g_path);
		if (!w.open(QIODevice::WriteOnly | QIODevice::Truncate))
			abort();
		w.write(reinterpret_cast<const char*>(data), static_cast<qint64>(size));
	}
	QFile f(g_path);
	if (!f.open(QIODevice::ReadOnly))
		abort();
	TleDataHash hash;
	Satellites::parseDataFile(f, hash, false, QStringLiteral("https://celestrak.org/fuzz.txt"));
	return 0;
}
