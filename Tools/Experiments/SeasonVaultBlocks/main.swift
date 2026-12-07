import Foundation

let boundary = CareerArchivePage.maximumBlockSize
precondition(!SeasonVaultBlocks.shouldAttempt(boundary))
precondition(SeasonVaultBlocks.shouldAttempt(boundary + 1))
var raw = Data(count: boundary + 1)
for (index, offset) in stride(from: 0, to: raw.count, by: SeasonVaultBlocks.blockSize).enumerated() {
    raw[offset] = UInt8(index + 1)
}
guard let packed = SeasonVaultBlocks.storing(raw) else {
    fatalError("The Apple writer should compress the oversized synthetic vault")
}
let restored = try packed.read()
precondition(restored == raw)
precondition(packed.blocks.count == 9)
let storedBytes = packed.blocks.reduce(0) { $0 + $1.bytes.count }
precondition(storedBytes < raw.count)
print("Oversized vault: \(raw.count) raw bytes, \(storedBytes) block bytes, \(packed.blocks.count) blocks.")
