// readStelIniFile / writeStelIniFile: Stellarium's own INI parser behind config.ini,
// landscape.ini, scenery3d.ini and the solar system ini files (registered as a
// QSettings format). Parse, then serialize the parsed map back.
#include "fuzz_common.hpp"
#include "StelIniParser.hpp"
#include <QBuffer>
#include <QByteArray>

extern "C" int LLVMFuzzerInitialize(int* argc, char*** argv) { stelFuzzInit(argc, argv); return 0; }

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
	QByteArray in(reinterpret_cast<const char*>(data), static_cast<qsizetype>(size));
	QBuffer buf(&in);
	buf.open(QIODevice::ReadOnly);
	QSettings::SettingsMap map;
	if (readStelIniFile(buf, map))
	{
		QByteArray outBytes;
		QBuffer out(&outBytes);
		out.open(QIODevice::WriteOnly);
		writeStelIniFile(out, map);
	}
	return 0;
}
