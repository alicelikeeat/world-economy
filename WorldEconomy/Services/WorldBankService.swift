import Foundation

/// 世界银行开放数据 API（免费，无需密钥）
struct WorldBankService {
    enum ServiceError: LocalizedError {
        case badURL, badResponse(Int), unexpectedPayload(String)
        var errorDescription: String? {
            switch self {
            case .badURL: return "请求地址无效"
            case .badResponse(let code): return "服务器返回 \(code)"
            case .unexpectedPayload(let s): return "数据格式异常：\(s)"
            }
        }
    }

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 40
        config.timeoutIntervalForResource = 90
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    /// 一次请求拿到所有国家的某个指标。返回 [国家代码: [[年份, 数值]]]
    func fetch(indicator: String, countries: [String], from: Int = 1990, to: Int = 2030) async throws -> [String: [[Double]]] {
        let codes = countries.joined(separator: ";")
        let urlString = "https://api.worldbank.org/v2/country/\(codes)/indicator/\(indicator)?format=json&date=\(from):\(to)&per_page=20000"
        guard let url = URL(string: urlString) else { throw ServiceError.badURL }
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ServiceError.badResponse(http.statusCode)
        }
        let root = try JSONSerialization.jsonObject(with: data)
        guard let array = root as? [Any], array.count >= 2, let rows = array[1] as? [[String: Any]] else {
            throw ServiceError.unexpectedPayload(indicator)
        }
        var result: [String: [[Double]]] = [:]
        for row in rows {
            var code = row["countryiso3code"] as? String ?? ""
            if code.isEmpty, let c = row["country"] as? [String: Any], let id = c["id"] as? String { code = id }
            guard !code.isEmpty,
                  let dateString = row["date"] as? String, let year = Int(dateString),
                  let number = row["value"] as? NSNumber else { continue }
            result[code, default: []].append([Double(year), number.doubleValue])
        }
        for key in result.keys {
            result[key]?.sort { $0[0] < $1[0] }
        }
        return result
    }
}
