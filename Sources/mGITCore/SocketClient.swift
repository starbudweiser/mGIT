import Foundation
import Darwin

public enum SocketClient {
    /// Envoie une requête JSON sur une ligne au socket Unix de mGIT.app.
    /// Retourne `nil` seulement si la requête n'a pas pu être remise (appli fermée). Une fois remise, l'absence de
    /// réponse est une erreur : rejouer la commande en autonome l'exécuterait une seconde fois (« undo » doublé).
    public static func send(_ request: BridgeRequest, socketPath: String = AppPaths.socketPath, timeoutSeconds: Int = 120) -> BridgeResponse? {
        guard FileManager.default.fileExists(atPath: socketPath) else { return nil }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        guard socketPath.utf8.count < maxLen else { return nil }
        _ = socketPath.withCString { cstr in
            withUnsafeMutablePointer(to: &addr.sun_path.0) { dest in
                strncpy(dest, cstr, maxLen - 1)
            }
        }

        let addrLen = socklen_t(MemoryLayout<sockaddr_un>.size)
        let connected = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                connect(fd, sockPtr, addrLen)
            }
        }
        guard connected == 0 else { return nil }

        var timeout = timeval(tv_sec: timeoutSeconds, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        guard var payload = try? JSONEncoder().encode(request) else { return nil }
        payload.append(0x0A) // '\n'

        let written = payload.withUnsafeBytes { raw in
            write(fd, raw.baseAddress, payload.count)
        }
        guard written == payload.count else { return nil }

        var responseData = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        while true {
            let n = read(fd, &buffer, buffer.count)
            if n > 0 {
                responseData.append(buffer, count: n)
                if buffer.prefix(n).contains(0x0A) { break }
            } else {
                break
            }
        }

        return (try? JSONDecoder().decode(BridgeResponse.self, from: responseData))
            ?? BridgeResponse(ok: false, error: "mGIT n'a pas répondu : la commande a peut-être été exécutée, vérifiez avant de la relancer.")
    }
}
