import Foundation

enum DataHelper {
    static func convertArrayToInString(_ strArray: [String]) -> String {
        var inString = strArray.joined(separator: ",")
        inString = inString.replacingOccurrences(of: ",", with: "','")
        inString = "'" + inString + "'"

        return inString
    }

    static func run(query: String, values: [Any]?, onQueue: GRDBQueue, fileID: String = #fileID, function: String = #function) {
        onQueue.write(fileID: fileID, function: function) { db in
            try db.executeUpdate(query, values: values)
        }
    }
}
