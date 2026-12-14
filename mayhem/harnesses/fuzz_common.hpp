// Shared setup for the Stellarium libFuzzer harnesses: one QCoreApplication for the
// process (Qt I/O classes expect it) and a silent message handler so qWarning() spam on
// malformed input does not slow the fuzzer. Neither is changed by any input.
#pragma once
#include <QCoreApplication>
#include <QtGlobal>

static void stelFuzzQuietHandler(QtMsgType type, const QMessageLogContext&, const QString&)
{
	// qFatal still aborts (the default handler would too) so a Qt fatal is a finding.
	if (type == QtFatalMsg)
		abort();
}

static inline void stelFuzzInit(int* argc, char*** argv)
{
	// A harness that needs Qt Gui types creates its QGuiApplication first; keep that one.
	if (!QCoreApplication::instance())
		new QCoreApplication(*argc, *argv);
	qInstallMessageHandler(stelFuzzQuietHandler);
}
