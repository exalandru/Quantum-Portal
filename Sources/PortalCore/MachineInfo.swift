import Foundation

public enum MachineInfo {
    /// e.g. `M4 Max · 128 GB`.
    public static func summary() -> String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var chip = "Mac"
        if size > 0 {
            var buffer = [CChar](repeating: 0, count: size)
            if sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0) == 0 {
                chip = String(cString: buffer).replacingOccurrences(of: "Apple ", with: "")
            }
        }
        let gb = Int((Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824).rounded())
        return "\(chip) · \(gb) GB"
    }
}
