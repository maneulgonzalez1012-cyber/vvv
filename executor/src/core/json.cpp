#include "vvv/json.h"

#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>

namespace vvv {

namespace {
const Json kNull;
}

Json Json::object() { Json j; j.type_ = Type::Object; return j; }
Json Json::array() { Json j; j.type_ = Type::Array; return j; }
Json Json::str(std::string v) { Json j; j.type_ = Type::String; j.str_ = std::move(v); return j; }
Json Json::num(double v) { Json j; j.type_ = Type::Number; j.num_ = v; return j; }
Json Json::boolean(bool v) { Json j; j.type_ = Type::Bool; j.bool_ = v; return j; }

bool Json::has(const std::string& key) const { return object_.find(key) != object_.end(); }

const Json& Json::at(const std::string& key) const {
    auto it = object_.find(key);
    return it == object_.end() ? kNull : it->second;
}

Json& Json::set(const std::string& key, Json value) {
    type_ = Type::Object;
    object_[key] = std::move(value);
    return object_[key];
}

Json& Json::push(Json value) {
    type_ = Type::Array;
    array_.push_back(std::move(value));
    return array_.back();
}

std::string jsonQuote(const std::string& s) {
    std::string out = "\"";
    for (unsigned char c : s) {
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    char buf[8];
                    snprintf(buf, sizeof(buf), "\\u%04x", c);
                    out += buf;
                } else {
                    out.push_back(char(c));
                }
        }
    }
    out += "\"";
    return out;
}

void Json::dumpTo(std::string& out) const {
    switch (type_) {
        case Type::Null: out += "null"; break;
        case Type::Bool: out += bool_ ? "true" : "false"; break;
        case Type::Number: {
            char buf[40];
            if (num_ == std::floor(num_) && std::fabs(num_) < 1e15)
                snprintf(buf, sizeof(buf), "%lld", (long long)num_);
            else
                snprintf(buf, sizeof(buf), "%.10g", num_);
            out += buf;
            break;
        }
        case Type::String: out += jsonQuote(str_); break;
        case Type::Array: {
            out += "[";
            for (size_t i = 0; i < array_.size(); i++) {
                if (i) out += ",";
                array_[i].dumpTo(out);
            }
            out += "]";
            break;
        }
        case Type::Object: {
            out += "{";
            bool first = true;
            for (const auto& kv : object_) {
                if (!first) out += ",";
                first = false;
                out += jsonQuote(kv.first);
                out += ":";
                kv.second.dumpTo(out);
            }
            out += "}";
            break;
        }
    }
}

std::string Json::dump() const {
    std::string out;
    dumpTo(out);
    return out;
}

// ------------------------------------------------------------------ parser
namespace {

struct Parser {
    const std::string& s;
    size_t i = 0;
    std::string err;

    explicit Parser(const std::string& text) : s(text) {}

    void skip() {
        while (i < s.size() && (s[i] == ' ' || s[i] == '\t' || s[i] == '\n' || s[i] == '\r')) i++;
    }

    bool fail(const char* msg) {
        if (err.empty()) err = std::string(msg) + " en offset " + std::to_string(i);
        return false;
    }

    bool parseValue(Json& out) {
        skip();
        if (i >= s.size()) return fail("fin de entrada inesperado");
        char c = s[i];
        switch (c) {
            case '{': return parseObject(out);
            case '[': return parseArray(out);
            case '"': {
                std::string v;
                if (!parseString(v)) return false;
                out = Json::str(v);
                return true;
            }
            case 't':
                if (s.compare(i, 4, "true") == 0) { i += 4; out = Json::boolean(true); return true; }
                return fail("token invalido");
            case 'f':
                if (s.compare(i, 5, "false") == 0) { i += 5; out = Json::boolean(false); return true; }
                return fail("token invalido");
            case 'n':
                if (s.compare(i, 4, "null") == 0) { i += 4; out = Json(); return true; }
                return fail("token invalido");
            default: {
                size_t start = i;
                while (i < s.size() && (isdigit((unsigned char)s[i]) || s[i] == '-' || s[i] == '+' ||
                                         s[i] == '.' || s[i] == 'e' || s[i] == 'E'))
                    i++;
                if (start == i) return fail("valor invalido");
                out = Json::num(std::strtod(s.substr(start, i - start).c_str(), nullptr));
                return true;
            }
        }
    }

    bool parseString(std::string& out) {
        if (i >= s.size() || s[i] != '"') return fail("se esperaba string");
        i++;
        out.clear();
        while (i < s.size()) {
            char c = s[i++];
            if (c == '"') return true;
            if (c == '\\') {
                if (i >= s.size()) return fail("escape truncado");
                char e = s[i++];
                switch (e) {
                    case 'n': out += '\n'; break;
                    case 't': out += '\t'; break;
                    case 'r': out += '\r'; break;
                    case 'b': out += '\b'; break;
                    case 'f': out += '\f'; break;
                    case 'u': {
                        if (i + 4 > s.size()) return fail("escape unicode truncado");
                        unsigned cp = unsigned(strtoul(s.substr(i, 4).c_str(), nullptr, 16));
                        i += 4;
                        if (cp < 0x80) {
                            out += char(cp);
                        } else if (cp < 0x800) {
                            out += char(0xC0 | (cp >> 6));
                            out += char(0x80 | (cp & 0x3F));
                        } else {
                            out += char(0xE0 | (cp >> 12));
                            out += char(0x80 | ((cp >> 6) & 0x3F));
                            out += char(0x80 | (cp & 0x3F));
                        }
                        break;
                    }
                    default: out += e;
                }
            } else {
                out += c;
            }
        }
        return fail("string sin cerrar");
    }

    bool parseArray(Json& out) {
        out = Json::array();
        i++; // [
        skip();
        if (i < s.size() && s[i] == ']') { i++; return true; }
        while (true) {
            Json v;
            if (!parseValue(v)) return false;
            out.push(v);
            skip();
            if (i >= s.size()) return fail("array sin cerrar");
            if (s[i] == ',') { i++; continue; }
            if (s[i] == ']') { i++; return true; }
            return fail("se esperaba , o ]");
        }
    }

    bool parseObject(Json& out) {
        out = Json::object();
        i++; // {
        skip();
        if (i < s.size() && s[i] == '}') { i++; return true; }
        while (true) {
            skip();
            std::string key;
            if (!parseString(key)) return false;
            skip();
            if (i >= s.size() || s[i] != ':') return fail("se esperaba :");
            i++;
            Json v;
            if (!parseValue(v)) return false;
            out.set(key, v);
            skip();
            if (i >= s.size()) return fail("objeto sin cerrar");
            if (s[i] == ',') { i++; continue; }
            if (s[i] == '}') { i++; return true; }
            return fail("se esperaba , o }");
        }
    }
};

} // namespace

bool Json::parse(const std::string& text, Json& out, std::string& err) {
    Parser p(text);
    if (!p.parseValue(out)) {
        err = p.err;
        return false;
    }
    return true;
}

} // namespace vvv
