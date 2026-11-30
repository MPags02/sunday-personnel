/// Resting between snaps clears acute fatigue. Repeated touches make that recovery
/// slower for a runner whose present conditioning cannot sustain the full workload.
struct BackfieldWorkload {
    let floor: Double
    let recovery: Double

    init(touches: Int, stamina: Double) {
        let freshTouches = 7 + (stamina - 65) / 6
        let repeatedWork = max(0, Double(touches) - freshTouches)
        floor = min(0.76, repeatedWork * 0.068)
        let conditioning = min(1, max(0, (68 - stamina) / 24))
        recovery = 0.13 * (1 - 0.48 * conditioning * min(1, repeatedWork / 7))
    }
}
