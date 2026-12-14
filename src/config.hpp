/**
 * @file config.hpp
 * @author glutamate
 * @brief
 * @version 0.1
 * @date 2024-05-19
 *
 * @copyright Copyright (c) 2024
 *
 */
#pragma once

#include <algorithm>
#include <format>
#include <fstream>
#include <functional>
#include <string>
#include <unordered_map>
#include <vector>

struct Config {
    void syncWithFile(const std::string &filePath) {
        data.clear();
        if (auto ifs = std::ifstream(filePath); ifs) {
            std::string lineBuffer;
            while (!ifs.eof()) {
                std::getline(ifs, lineBuffer);
                if (lineBuffer.empty()) {
                    continue;
                }
                std::string_view line{lineBuffer};
                auto p = line.find_first_of('=');
                if (p == std::string_view::npos) {
                    continue; // 没有 '=' 的行不是合法配置项，直接跳过
                }
                auto key = line.substr(0, p);
                auto value = line.substr(p + 1);
                // 注意：修剪 value 时必须用 value 自己的长度，
                // 原来误用了 key，会把 value 截断成 key 的长度。
                auto trim = [](std::string_view sv) {
                    auto first = sv.find_first_not_of(' ');
                    if (first == std::string_view::npos) {
                        return std::string_view{};
                    }
                    auto last = sv.find_last_not_of(' ');
                    return sv.substr(first, last - first + 1);
                };
                key = trim(key);
                value = trim(value);
                setValueWithoutWriteFile(std::string(key), std::string(value));
            }
        }
        f = std::ofstream{filePath};
        writeFile();
    }

    void listen(const std::string &key, std::function<void(const std::string &)> f) {
        if (auto it = data.find(key); it != data.end()) {
            f(it->second);
        }
        callbacks[key].push_back(std::move(f));
    }

    void setValue(const std::string &key, std::string value) {
        setValueWithoutWriteFile(key, std::move(value));
        writeFile();
    }

    bool isKeyListened(const std::string &key) { return callbacks.contains(key); }

    const std::string &getValue(const std::string &key) {
        auto it = data.find(key);
        if (it == data.end()) {
            static std::string fallback = "[unspecified]";
            return fallback;
        }
        return it->second;
    }

    const std::unordered_map<std::string, std::vector<std::function<void(const std::string &)>>> &getCallBacks() {
        return callbacks;
    }

  private:
    void setValueWithoutWriteFile(const std::string &key, std::string value) {
        data[key] = std::move(value);
        // writeFile();
        auto it = callbacks.find(key);
        if (it == callbacks.end()) {
            return;
        }
        std::ranges::for_each(it->second, [&v{data[key]}](auto &fun) { fun(v); });
    }

    void writeFile() {
        if (f) {
            f.seekp(0);
            for (auto &&[k, v] : data) {
                f << std::format("{}={}\n", k, v);
            }
            f.flush();
        }
    }

    std::ofstream f;
    std::unordered_map<std::string, std::string> data;
    std::unordered_map<std::string, std::vector<std::function<void(const std::string &)>>> callbacks;
};