// SolarSystemEditor's MPC packed-designation decoders: the public static slots
// unpackMinorPlanetIAUDesignation / unpackCometIAUDesignation, which decode the packed
// designation field of the MPC one-line element files the plugin imports (also exposed to
// scripts). The SolarSystemEditor instance needs a running StelApp (its constructor calls
// GETSTELMODULE), so the readMpcOneLine* members cannot be reached standalone.
// First byte selects the decoder; each further line of the input is one packed designation.
// unpackCometIAUDesignation states its contract as Q_ASSERT(packedDesignation.length()==7)
// (SolarSystemEditor.cpp:1796), and its caller checks that length first (line 732), so only
// 7-character lines are passed to it.
#include "fuzz_common.hpp"
#include "SolarSystemEditor.hpp"
#include <QString>
#include <QStringList>

extern "C" int LLVMFuzzerInitialize(int* argc, char*** argv) { stelFuzzInit(argc, argv); return 0; }

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
	if (size < 1)
		return -1;
	const bool comet = data[0] & 1;
	const QStringList lines = QString::fromUtf8(reinterpret_cast<const char*>(data + 1), static_cast<qsizetype>(size - 1)).split('\n');
	for (const QString& l : lines)
	{
		if (comet)
		{
			if (l.length() == 7)
				(void)SolarSystemEditor::unpackCometIAUDesignation(l);
		}
		else
			(void)SolarSystemEditor::unpackMinorPlanetIAUDesignation(l);
	}
	return 0;
}
