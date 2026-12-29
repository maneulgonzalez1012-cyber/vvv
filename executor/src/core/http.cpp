#include "vvv/http.h"

#include <cctype>
#include <cstdio>
#include <cstring>
#include <sstream>
#include <vector>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
using socklen_t = int;
#define VVV_CLOSE closesocket
#define VVV_SOCK_ERR WSAGetLastError()
#else
#include <arpa/inet.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <sys/socket.h>
#include <unistd.h>
#define VVV_CLOSE ::close
#define VVV_SOCK_ERR errno
#endif

namespace vvv {

std::string HttpRequest::param(const std::string& key) const {
    size_t pos = 0;
    while (pos < query.size()) {
        size_t amp = query.find('&', pos);
        std::string kv = query.substr(pos, amp == std::string::npos ? std::string::npos : amp - pos);
        size_t eq = kv.find('=');
        if (eq != std::string::npos) {
            if (kv.substr(0, eq) == key) return kv.substr(eq + 1);
        } else if (kv == key) {
            return "";
        }
        if (amp == std::string::npos) break;
        pos = amp + 1;
    }
    return "";
}

HttpResponse HttpResponse::json(const std::string& body) {
    HttpResponse r;
    r.contentType = "application/json; charset=utf-8";
    r.body = body;
    return r;
}

HttpResponse HttpResponse::text(const std::string& body, const std::string& ct) {
    HttpResponse r;
    r.contentType = ct;
    r.body = body;
    return r;
}

HttpResponse HttpResponse::notFound() {
    HttpResponse r;
    r.status = 404;
    r.body = "{\"error\":\"not found\"}";
    return r;
}

#ifdef _WIN32
struct WinsockInit {
    WinsockInit() {
        WSADATA wsa;
        WSAStartup(MAKEWORD(2, 2), &wsa);
    }
    ~WinsockInit() { WSACleanup(); }
};
static WinsockInit g_winsock;
#endif

HttpServer::~HttpServer() { stop(); }

bool HttpServer::start(const std::string& host, int port, Handler handler, std::string& err) {
    handler_ = std::move(handler);

    listenFd_ = static_cast<int>(socket(AF_INET, SOCK_STREAM, 0));
    if (listenFd_ < 0) {
        err = "no se pudo crear el socket";
        return false;
    }

    int yes = 1;
    setsockopt(listenFd_, SOL_SOCKET, SO_REUSEADDR, reinterpret_cast<const char*>(&yes), sizeof(yes));

    sockaddr_in addr{};
    addr.sin_family = AF_INET;
    addr.sin_port = htons(static_cast<uint16_t>(port));
    if (host.empty() || host == "0.0.0.0")
        addr.sin_addr.s_addr = INADDR_ANY;
    else
        inet_pton(AF_INET, host.c_str(), &addr.sin_addr);

    if (bind(listenFd_, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) != 0) {
        err = "bind fallo (puerto ocupado?)";
        VVV_CLOSE(listenFd_);
        listenFd_ = -1;
        return false;
    }
    if (listen(listenFd_, 32) != 0) {
        err = "listen fallo";
        VVV_CLOSE(listenFd_);
        listenFd_ = -1;
        return false;
    }

    // puerto real (por si se pidio 0)
    sockaddr_in bound{};
    socklen_t len = sizeof(bound);
    if (getsockname(listenFd_, reinterpret_cast<sockaddr*>(&bound), &len) == 0)
        port_ = ntohs(bound.sin_port);
    else
        port_ = port;

    running_ = true;
    acceptThread_ = std::thread(&HttpServer::acceptLoop, this);
    return true;
}

void HttpServer::stop() {
    if (!running_.exchange(false)) return;
    if (listenFd_ >= 0) {
#ifdef _WIN32
        closesocket(listenFd_);
#else
        ::shutdown(listenFd_, SHUT_RDWR);
        ::close(listenFd_);
#endif
        listenFd_ = -1;
    }
    if (acceptThread_.joinable()) acceptThread_.join();
}

void HttpServer::acceptLoop() {
    while (running_.load()) {
        sockaddr_in cli{};
        socklen_t len = sizeof(cli);
        int fd = static_cast<int>(accept(listenFd_, reinterpret_cast<sockaddr*>(&cli), &len));
        if (fd < 0) {
            if (!running_.load()) break;
            continue;
        }
        handleConnection(fd);
        VVV_CLOSE(fd);
    }
}

void HttpServer::handleConnection(int clientFd) {
    std::string raw;
    char buf[8192];

    // leer cabeceras
    size_t headerEnd = std::string::npos;
    while (true) {
#ifdef _WIN32
        int n = recv(clientFd, buf, sizeof(buf), 0);
#else
        ssize_t n = recv(clientFd, buf, sizeof(buf), 0);
#endif
        if (n <= 0) return;
        raw.append(buf, size_t(n));
        headerEnd = raw.find("\r\n\r\n");
        if (headerEnd != std::string::npos) break;
        if (raw.size() > (1 << 20)) return;
    }

    std::string head = raw.substr(0, headerEnd);
    std::string rest = raw.substr(headerEnd + 4);

    std::istringstream hs(head);
    std::string line;
    HttpRequest req;
    std::string target;
    if (std::getline(hs, line)) {
        std::istringstream ls(line);
        std::string version;
        ls >> req.method >> target >> version;
    }
    size_t q = target.find('?');
    if (q == std::string::npos) {
        req.path = target;
    } else {
        req.path = target.substr(0, q);
        req.query = target.substr(q + 1);
    }
    while (std::getline(hs, line)) {
        size_t colon = line.find(':');
        if (colon == std::string::npos) continue;
        std::string k = line.substr(0, colon);
        std::string v = line.substr(colon + 1);
        while (!v.empty() && (v.front() == ' ' || v.front() == '\t')) v.erase(v.begin());
        while (!v.empty() && (v.back() == '\r' || v.back() == '\n')) v.pop_back();
        for (char& c : k) c = char(::tolower((unsigned char)c));
        req.headers[k] = v;
    }

    // cuerpo
    size_t contentLength = 0;
    auto it = req.headers.find("content-length");
    if (it != req.headers.end()) contentLength = size_t(std::strtoul(it->second.c_str(), nullptr, 10));
    while (rest.size() < contentLength) {
#ifdef _WIN32
        int n = recv(clientFd, buf, sizeof(buf), 0);
#else
        ssize_t n = recv(clientFd, buf, sizeof(buf), 0);
#endif
        if (n <= 0) break;
        rest.append(buf, size_t(n));
    }
    req.body = rest.substr(0, contentLength);

    HttpResponse res = handler_ ? handler_(req) : HttpResponse::notFound();

    std::ostringstream out;
    out << "HTTP/1.1 " << res.status << " " << (res.status == 200 ? "OK" : "Error") << "\r\n";
    out << "Content-Type: " << res.contentType << "\r\n";
    out << "Content-Length: " << res.body.size() << "\r\n";
    out << "Cache-Control: no-store\r\n";
    out << "Connection: close\r\n\r\n";
    out << res.body;

    const std::string payload = out.str();
    size_t sent = 0;
    while (sent < payload.size()) {
#ifdef _WIN32
        int n = send(clientFd, payload.data() + sent, int(payload.size() - sent), 0);
#else
        ssize_t n = send(clientFd, payload.data() + sent, payload.size() - sent, MSG_NOSIGNAL);
#endif
        if (n <= 0) break;
        sent += size_t(n);
    }
}

} // namespace vvv
