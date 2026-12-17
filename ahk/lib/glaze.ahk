; GlazeWM's CLI sends one text message to its loopback WebSocket. Keep that
; connection open between keys. A stalled WM must not hang the hotkey host:
; WinHttpWebSocketReceive ignores WinHttpSetTimeouts after the upgrade.
#DllLoad ws2_32.dll

class GlazeSocket {
    static socket := -1
    static poll := Buffer(A_PtrSize * 2, 0)
    static reply := Buffer(65536)

    static Request(message, &sent) {
        sent := false
        previous := A_IsCritical
        Critical true  ; A timer or another hotkey must not consume this reply.
        try {
            this.deadline := DllCall("GetTickCount64", "int64") + 250
            ; An idle, unsubscribed socket is readable only when the WM closed it.
            if this.socket != -1 {
                NumPut("ushort", 0x100, this.poll, A_PtrSize)
                if DllCall("ws2_32\WSAPoll", "ptr", this.poll, "uint", 1, "int", 0)
                    this.Disconnect()
            }
            if this.socket = -1
                this.Connect()
            this.SendText(message)
            sent := true
            result := this.ReceiveText()
            if InStr(result, '{"messageType":"client_response","clientMessage":"' message '"', true) != 1
                throw OSError()
            return result
        } catch OSError {
            this.Disconnect()
            return ""
        } finally {
            Critical previous
        }
    }

    static Disconnect() {
        if this.socket != -1
            DllCall("ws2_32\closesocket", "ptr", this.socket)
        this.socket := -1
    }

    static Base64(bytes) {
        chars := 4 * Ceil(bytes.Size / 3) + 1
        encoded := Buffer(chars * 2)
        if !DllCall("crypt32\CryptBinaryToStringW", "ptr", bytes, "uint", bytes.Size, "uint", 0x40000001, "ptr", encoded, "uint*", &chars)
            throw OSError()
        return StrGet(encoded)
    }

    static Connect() {
        static started := DllCall("ws2_32\WSAStartup", "ushort", 0x202, "ptr", Buffer(512))
        if started || (this.socket := DllCall("ws2_32\socket", "int", 2, "int", 1, "int", 6, "ptr")) = -1
            throw OSError()
        NumPut("ptr", this.socket, this.poll)
        nonblocking := 1
        if DllCall("ws2_32\ioctlsocket", "ptr", this.socket, "uint", 0x8004667e, "uint*", &nonblocking) ; FIONBIO
            throw OSError()
        address := Buffer(16, 0)
        NumPut("ushort", 2, "ushort", DllCall("ws2_32\htons", "ushort", 6123, "ushort"), "uint", 0x0100007f, address)
        if DllCall("ws2_32\connect", "ptr", this.socket, "ptr", address, "int", 16)
            && DllCall("ws2_32\WSAGetLastError") != 10035 ; WSAEWOULDBLOCK
            throw OSError()
        this.Wait(0x10) ; POLLWRNORM
        nonce := Buffer(16)
        if DllCall("bcrypt\BCryptGenRandom", "ptr", 0, "ptr", nonce, "uint", 16, "uint", 2)
            throw OSError()
        key := this.Base64(nonce)
        header := "GET / HTTP/1.1`r`nHost: 127.0.0.1:6123`r`nUpgrade: websocket`r`nConnection: Upgrade`r`n"
            . "Sec-WebSocket-Version: 13`r`nSec-WebSocket-Key: " key "`r`n`r`n"
        bytes := Buffer(StrPut(header, "UTF-8"))
        StrPut(header, bytes, "UTF-8")
        this.Send(bytes, bytes.Size - 1)
        ; This connection has no subscriptions. Nothing follows the handshake until we send a command.
        n := 0
        loop {
            this.Wait(0x100) ; POLLRDNORM
            size := DllCall("ws2_32\recv", "ptr", this.socket, "ptr", this.reply.Ptr + n, "int", 4096 - n, "int", 0)
            if size <= 0 || (n += size) >= 4096
                throw OSError()
            if n >= 4 && NumGet(this.reply, n - 4, "uint") = 0x0a0d0a0d
                break
        }
        response := StrGet(this.reply, n, "UTF-8")
        challenge := key "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
        hash := Buffer(20), length := hash.Size
        if InStr(response, "HTTP/1.1 101 ", true) != 1
            || !RegExMatch(response, "i)`r`nSec-WebSocket-Accept: *([^`r`n]+)", &accept)
            || !DllCall("crypt32\CryptHashCertificate2", "str", "SHA1", "uint", 0, "ptr", 0, "astr", challenge
                , "uint", StrLen(challenge), "ptr", hash, "uint*", &length)
            || !(accept[1] == this.Base64(hash))
            throw OSError()
    }

    static Wait(events) {
        remaining := this.deadline - DllCall("GetTickCount64", "int64")
        NumPut("ushort", events, this.poll, A_PtrSize)
        if remaining <= 0 || DllCall("ws2_32\WSAPoll", "ptr", this.poll, "uint", 1, "int", remaining) != 1
            || !(NumGet(this.poll, A_PtrSize + 2, "ushort") & events)
            throw OSError()
    }

    static Send(bytes, size) {
        if DllCall("ws2_32\send", "ptr", this.socket, "ptr", bytes, "int", size, "int", 0) != size
            throw OSError()
    }

    static SendText(message) {
        n := StrPut(message, "UTF-8") - 1
        if n >= 126 ; Longer commands go through the CLI.
            throw OSError()
        frame := Buffer(n + 7)
        NumPut("uchar", 0x81, "uchar", 0x80 | n, frame)
        if DllCall("bcrypt\BCryptGenRandom", "ptr", 0, "ptr", frame.Ptr + 2, "uint", 4, "uint", 2)
            throw OSError()
        StrPut(message, frame.Ptr + 6, n + 1, "UTF-8")
        loop n
            NumPut("uchar", NumGet(frame, 5 + A_Index, "uchar") ^ NumGet(frame, 2 + Mod(A_Index - 1, 4), "uchar"), frame, 5 + A_Index)
        this.Send(frame, n + 6)
    }

    static ReadExact(offset, size) {
        while size > 0 {
            this.Wait(0x100)
            n := DllCall("ws2_32\recv", "ptr", this.socket, "ptr", this.reply.Ptr + offset, "int", size, "int", 0)
            if n <= 0
                throw OSError()
            offset += n, size -= n
        }
    }

    static ReceiveText() {
        ; GlazeWM sends one unmasked, unfragmented text frame per request.
        this.ReadExact(0, 2)
        size := NumGet(this.reply, 1, "uchar")
        if NumGet(this.reply, 0, "uchar") != 0x81 || size > 127
            throw OSError()
        if size >= 126 {
            bytes := size = 126 ? 2 : 8
            this.ReadExact(0, bytes)
            size := 0
            loop bytes {
                size := size * 256 + NumGet(this.reply, A_Index - 1, "uchar")
                if size > 16777216
                    throw OSError()
            }
        }
        if size > this.reply.Size
            this.reply.Size := size
        this.ReadExact(0, size)
        return StrGet(this.reply, size, "UTF-8")
    }
}
