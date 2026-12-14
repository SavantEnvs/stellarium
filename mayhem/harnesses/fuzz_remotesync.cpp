// RemoteSync wire protocol: the bytes a TCP peer sends to a Stellarium RemoteSync server or
// client. Mirrors SyncRemotePeer::receiveMessage (plugins/RemoteSync/src/SyncProtocol.cpp):
// read a SyncHeader with the protocol's QDataStream version, reject an unknown type, wait for
// the whole body, then deserialize it with the matching SyncMessage subclass the handlers use
// (SyncMessages.hpp). A rejected message ends the stream, as the peer drops the connection.
// Nothing is sent back: receiveMessage never re-serializes an incoming message.
// Stellarium runs a QGuiApplication, and a StelPropertyUpdate QVariant may carry Gui types
// (QPixmap/QBitmap need one to load), so the harness creates one on the offscreen platform.
#include "fuzz_common.hpp"
#include <QGuiApplication>
#include "SyncProtocol.hpp"
#include "SyncMessages.hpp"
#include <QBuffer>
#include <QByteArray>
#include <QDataStream>
#include <memory>

using namespace SyncProtocol;

extern "C" int LLVMFuzzerInitialize(int* argc, char*** argv)
{
	if (qEnvironmentVariableIsEmpty("QT_QPA_PLATFORM"))
		qputenv("QT_QPA_PLATFORM", "offscreen");
	new QGuiApplication(*argc, *argv);
	stelFuzzInit(argc, argv);
	return 0;
}

static std::unique_ptr<SyncMessage> makeMessage(quint8 type)
{
	switch (type)
	{
		case SYNC_ERROR: return std::make_unique<ErrorMessage>();
		case SERVER_CHALLENGE: return std::make_unique<ServerChallenge>();
		case CLIENT_CHALLENGE_RESPONSE: return std::make_unique<ClientChallengeResponse>();
		case SERVER_CHALLENGERESPONSEVALID: return std::make_unique<ServerChallengeResponseValid>();
		case ALIVE: return std::make_unique<Alive>();
		case TIME: return std::make_unique<Time>();
		case LOCATION: return std::make_unique<Location>();
		case SELECTION: return std::make_unique<Selection>();
		case STELPROPERTY: return std::make_unique<StelPropertyUpdate>();
		case VIEW: return std::make_unique<View>();
		default: return nullptr;
	}
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size)
{
	QByteArray in(reinterpret_cast<const char*>(data), static_cast<qsizetype>(size));
	QBuffer sock(&in);
	sock.open(QIODevice::ReadOnly);
	QDataStream stream(&sock);
	stream.setVersion(SYNC_DATASTREAM_VERSION);
	while (sock.bytesAvailable() >= SYNC_HEADER_SIZE)
	{
		SyncHeader header;
		stream >> header;
		std::unique_ptr<SyncMessage> msg = makeMessage(header.msgType);
		if (!msg)                                   // "invalid message type"
			break;
		if (sock.bytesAvailable() < header.dataSize) // body not complete yet
			break;
		if (!msg->deserialize(stream, header.dataSize))
			break;                                   // "was rejected": connection dropped
	}
	return 0;
}
