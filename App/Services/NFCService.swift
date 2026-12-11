import Foundation
import CoreNFC
import DymeCore

/// Reads (scan to toggle focus) and writes (pair a new sticker) Dyme NFC tags.
///
/// Background reading: because the payload is a `dyme://` URI, iPhone XS+ can read the
/// sticker with the app closed and open it via `onOpenURL` (see DymeApp).
/// Note: background tag reading of custom schemes may need a Universal Link instead (verify on device).
final class NFCService: NSObject, NFCNDEFReaderSessionDelegate {
    enum Mode { case scan, write(TagPayload) }

    private var session: NFCNDEFReaderSession?
    private var mode: Mode = .scan
    private var onURL: ((URL?) -> Void)?
    private var onWrite: ((Result<Void, Error>) -> Void)?

    static var isAvailable: Bool { NFCNDEFReaderSession.readingAvailable }

    func scan(completion: @escaping (URL?) -> Void) {
        mode = .scan
        onURL = completion
        begin(message: "Hold your iPhone near your Dyme sticker.")
    }

    func write(_ payload: TagPayload, completion: @escaping (Result<Void, Error>) -> Void) {
        mode = .write(payload)
        onWrite = completion
        begin(message: "Hold your iPhone near a blank sticker to pair it.")
    }

    private func begin(message: String) {
        guard Self.isAvailable else {
            onURL?(nil); onWrite?(.failure(NFCError.unavailable)); return
        }
        session = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: false)
        session?.alertMessage = message
        session?.begin()
    }

    // MARK: NFCNDEFReaderSessionDelegate

    func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {}

    func readerSession(_ session: NFCNDEFReaderSession, didDetect tags: [NFCNDEFTag]) {
        guard let tag = tags.first else { return }
        session.connect(to: tag) { [weak self] error in
            guard let self else { return }
            if let error { return self.fail(session, error) }
            switch self.mode {
            case .scan:
                tag.readNDEF { message, _ in
                    let url = message?.records.lazy.compactMap { $0.wellKnownTypeURIPayload() }.first
                    session.alertMessage = url == nil ? "Not a Dyme sticker." : "Got it."
                    session.invalidate()
                    DispatchQueue.main.async { self.onURL?(url) }
                }
            case .write(let payload):
                guard let record = NFCNDEFPayload.wellKnownTypeURIPayload(url: payload.url) else {
                    return self.fail(session, NFCError.encoding)
                }
                tag.writeNDEF(NFCNDEFMessage(records: [record])) { error in
                    if let error { return self.fail(session, error) }
                    session.alertMessage = "Sticker paired."
                    session.invalidate()
                    DispatchQueue.main.async { self.onWrite?(.success(())) }
                }
            }
        }
    }

    func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        self.session = nil
    }

    private func fail(_ session: NFCNDEFReaderSession, _ error: Error) {
        session.invalidate(errorMessage: "Couldn't read the sticker. Try again.")
        DispatchQueue.main.async {
            self.onURL?(nil)
            self.onWrite?(.failure(error))
        }
    }

    enum NFCError: Error { case unavailable, encoding }
}
