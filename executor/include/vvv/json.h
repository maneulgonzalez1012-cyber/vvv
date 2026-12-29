// vvv core — JSON minimo (parseo + escritura).
#pragma once

#include <map>
#include <memory>
#include <string>
#include <vector>

namespace vvv {

class Json {
public:
    enum class Type { Null, Bool, Number, String, Array, Object };

    Json() = default;
    static Json object();
    static Json array();
    static Json str(std::string v);
    static Json num(double v);
    static Json boolean(bool v);

    Type type() const { return type_; }
    bool isObject() const { return type_ == Type::Object; }
    bool isArray() const { return type_ == Type::Array; }
    bool isString() const { return type_ == Type::String; }

    // lectura
    std::string asString(const std::string& def = "") const { return type_ == Type::String ? str_ : def; }
    double asNumber(double def = 0) const { return type_ == Type::Number ? num_ : def; }
    bool asBool(bool def = false) const { return type_ == Type::Bool ? bool_ : def; }
    bool has(const std::string& key) const;
    const Json& at(const std::string& key) const;
    const std::vector<Json>& items() const { return array_; }

    // escritura
    Json& set(const std::string& key, Json value);
    Json& push(Json value);

    std::string dump() const;

    static bool parse(const std::string& text, Json& out, std::string& err);

private:
    void dumpTo(std::string& out) const;

    Type type_ = Type::Null;
    bool bool_ = false;
    double num_ = 0;
    std::string str_;
    std::vector<Json> array_;
    std::map<std::string, Json> object_;
};

// escapa una cadena para incrustarla en JSON
std::string jsonQuote(const std::string& s);

} // namespace vvv
