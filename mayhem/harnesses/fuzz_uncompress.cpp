// StelUtils::uncompress: gzip/zlib auto-detecting inflate over the bundled zlib
// (src/external/zlib). Stellarium uses it for .json.gz sky tiles, .obj.gz models and
// base_locations.bin.gz. Both public overloads are exercised.
#include "fuzz_common.hpp"
#include "StelUtils.hpp"
#include <QBuffer>
#include <QByteArray>

extern "C" int LLVMFuzzerInitialize(int* argc, char*** argv) { stelFuzzInit(argc, argv); return 0; }

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
	const QByteArray in(reinterpret_cast<const char*>(data), static_cast<qsizetype>(size));
	QByteArray out = StelUtils::uncompress(in);
	(void)out.size();

	// The device overload with a byte cap (as used for interleaved streams).
	QByteArray copy(in);
	QBuffer buf(&copy);
	buf.open(QIODevice::ReadOnly);
	QByteArray out2 = StelUtils::uncompress(buf, static_cast<qint64>(size / 2));
	(void)out2.size();
	return 0;
}
