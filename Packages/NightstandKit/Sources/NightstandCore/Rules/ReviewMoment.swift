import Foundation

/// When to ask, once, for an App Store rating: on a happy morning, never a hard one. A real night
/// brought the ship in on time, the harbour just reached a milestone, and this version hasn't asked.
public enum ReviewMoment {
    public static func isNow(result: NightResult, progress: WorldProgress, lastAskedVersion: String?, version: String) -> Bool {
        guard !result.isFastForward,
              result.outcome == .clearNight || result.outcome == .briefGlance,
              result.shipsArrived > 0,
              lastAskedVersion != version else { return false }
        return GameConstants.reviewMilestones.contains(progress.shipsDocked)
    }
}
