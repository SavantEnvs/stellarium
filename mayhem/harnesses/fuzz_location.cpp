// StelLocation readers: the two ways Stellarium loads observer locations from files.
//   first byte even -> each line of the rest goes through StelLocation::createFromLine, the
//                      user_locations.txt / base_locations.txt line parser. Lines are filtered
//                      exactly as StelLocationMgr::loadCities does before calling it
//                      (src/core/StelLocationMgr.cpp:654: skip empty, '#' and < 8 tab fields).
//   first byte odd  -> the rest is read as base_locations.bin: a Qt_5_2 QDataStream holding a
//                      QMap<QString, StelLocation> (operator>> in StelLocation.cpp), followed by
//                      the time-zone sanitising StelLocationMgr::loadCitiesBin applies to each entry.
#include "fuzz_common.hpp"
#include "StelLocation.hpp"
#include "StelLocationMgr.hpp"
#include <QByteArray>
#include <QDataStream>
#include <QIODevice>
#include <QMap>
#include <QString>
#include <QStringList>

extern "C" int LLVMFuzzerInitialize(int* argc, char*** argv) { stelFuzzInit(argc, argv); return 0; }

static void touch(const StelLocation& loc)
{
	(void)loc.serializeToLine();
	(void)loc.getID();
	(void)loc.isValid();
	QByteArray out;
	QDataStream os(&out, QIODevice::WriteOnly);
	os.setVersion(QDataStream::Qt_5_2);
	os << loc;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
	if (size < 1)
		return -1;
	const bool binary = data[0] & 1;
	QByteArray in(reinterpret_cast<const char*>(data + 1), static_cast<qsizetype>(size - 1));
	if (!binary)
	{
		const QStringList lines = QString::fromUtf8(in).split('\n');
		for (const QString& rawline : lines)
		{
			if (rawline.isEmpty() || rawline.startsWith('#') || (rawline.split("\t").count() < 8))
				continue;
			touch(StelLocation::createFromLine(rawline));
		}
	}
	else
	{
		QMap<QString, StelLocation> res;
		QDataStream ds(in);
		ds.setVersion(QDataStream::Qt_5_2);
		ds >> res;
		for (auto& loc : res)
		{
			loc.ianaTimeZone = StelLocationMgr::sanitizeTimezoneStringFromLocationDB(loc.ianaTimeZone);
			touch(loc);
		}
	}
	return 0;
}
