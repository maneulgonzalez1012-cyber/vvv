// vvv core — servidor HTTP minimo para el panel del executor.
#pragma once

#include <atomic>
#include <functional>
#include <map>
#include <string>
#include <thread>

namespace vvv {

struct HttpRequest {
    std::string method;
    std::string path;
    std::string query;
    std::string body;
    std::map<std::string, std::string> headers;

    std::string param(const std::string& key) const;
};

struct HttpResponse {
    int status = 200;
    std::string contentType = "application/json; charset=utf-8";
    std::string body;

    static HttpResponse json(const std::string& body);
    static HttpResponse text(const std::string& body, const std::string& ct = "text/plain; charset=utf-8");
    static HttpResponse notFound();
};

class HttpServer {
public:
    using Handler = std::function<HttpResponse(const HttpRequest&)>;

    HttpServer() = default;
    ~HttpServer();

    bool start(const std::string& host, int port, Handler handler, std::string& err);
    void stop();
    int port() const { return port_; }

private:
    void acceptLoop();
    void handleConnection(int clientFd);

    int listenFd_ = -1;
    int port_ = 0;
    std::atomic<bool> running_{false};
    std::thread acceptThread_;
    Handler handler_;
};

} // namespace vvv
