// StelOBJ::load(QIODevice&, basePath, ...): the Wavefront OBJ parser behind planet
// models and Scenery3d scenes, followed by the public post-processing a loaded model
// gets (vertex transform, split into arrays, short index conversion). basePath is an empty per-process temp
// directory, so `mtllib` references resolve to nothing and the result depends only on
// the input.
#include "fuzz_common.hpp"
#include "StelOBJ.hpp"
#include <QBuffer>
#include <QByteArray>
#include <QMatrix4x4>
#include <QTemporaryDir>

static QTemporaryDir* g_dir = nullptr;

extern "C" int LLVMFuzzerInitialize(int* argc, char*** argv)
{
	stelFuzzInit(argc, argv);
	g_dir = new QTemporaryDir();
	return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
	QByteArray in(reinterpret_cast<const char*>(data), static_cast<qsizetype>(size));
	QBuffer buf(&in);
	buf.open(QIODevice::ReadOnly);
	StelOBJ obj;
	if (obj.load(buf, g_dir->path(), StelOBJ::XYZ, size > 0 && (data[size - 1] & 1)))
	{
		QMatrix4x4 m;
		m.scale(2.0f);
		obj.transform(m);
		StelOBJ::V3Vec pos, nor, tan, bit;
		StelOBJ::V2Vec tex;
		obj.splitVertexData(&pos, &tex, &nor, &tan, &bit);
		(void)obj.getShortIndexList().size();
		(void)obj.getFaceCount();
	}
	return 0;
}
