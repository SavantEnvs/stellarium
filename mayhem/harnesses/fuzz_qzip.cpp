// Stel::QZipReader (src/external/qtcompress/qzip.cpp): ZIP central directory / local
// header parsing plus inflate through the bundled zlib. Used to install landscape
// archives and to import satellite TLE zips.
#include "fuzz_common.hpp"
#include "qzipreader.h"
#include <QBuffer>
#include <QByteArray>

extern "C" int LLVMFuzzerInitialize(int* argc, char*** argv) { stelFuzzInit(argc, argv); return 0; }

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
	QByteArray in(reinterpret_cast<const char*>(data), static_cast<qsizetype>(size));
	QBuffer buf(&in);
	buf.open(QIODevice::ReadOnly);
	Stel::QZipReader reader(&buf);
	if (!reader.isReadable())
		return 0;
	(void)reader.count();
	const auto infos = reader.fileInfoList();
	for (const auto& fi : infos)
	{
		if (fi.isFile)
			(void)reader.fileData(fi.filePath).size();
	}
	return 0;
}
