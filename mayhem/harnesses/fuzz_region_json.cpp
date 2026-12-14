// SphericalRegionP::loadFromJson: JSON sky-region descriptions (footprints of survey
// tiles and sky images) parsed by StelJsonParser into polygons, caps and convex
// regions, then tessellated by OctahedronPolygon / the bundled glues tessellator.
#include "fuzz_common.hpp"
#include "StelSphereGeometry.hpp"
#include <QByteArray>
#include <stdexcept>

extern "C" int LLVMFuzzerInitialize(int* argc, char*** argv) { stelFuzzInit(argc, argv); return 0; }

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
	const QByteArray in(reinterpret_cast<const char*>(data), static_cast<qsizetype>(size));
	try
	{
		SphericalRegionP r = SphericalRegionP::loadFromJson(in);
		if (r.data())
		{
			(void)r->getArea();
			(void)r->isEmpty();
			(void)r->toJSON().size();
		}
	}
	catch (std::runtime_error&)
	{
		// loadFromJson's documented way to reject malformed input.
	}
	return 0;
}
