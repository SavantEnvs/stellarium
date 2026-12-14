// StelOBJ::Material::loadFromFile: the MTL material library parser (a separate
// grammar from OBJ). The input is written to a .mtl file in a per-process temp
// directory, rewritten for every input.
#include "fuzz_common.hpp"
#include "StelOBJ.hpp"
#include <QFile>
#include <QTemporaryDir>

static QTemporaryDir* g_dir = nullptr;
static QString g_path;

extern "C" int LLVMFuzzerInitialize(int* argc, char*** argv)
{
	stelFuzzInit(argc, argv);
	g_dir = new QTemporaryDir();
	g_path = g_dir->filePath("input.mtl");
	return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
	{
		QFile f(g_path);
		if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate))
			abort();
		f.write(reinterpret_cast<const char*>(data), static_cast<qint64>(size));
	}
	StelOBJ::MaterialList mats = StelOBJ::Material::loadFromFile(g_path);
	(void)mats.size();
	return 0;
}
