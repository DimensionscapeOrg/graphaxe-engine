package gxe.assets;

/** Scheduling policy only: neither mode bypasses eligibility or backing readiness. */
enum abstract AssetPromotionMode(String) {
	/** Cooperatively prepare across frames. Normal interactive-game default. */
	var Paced = "paced";
	/** Prepare admitted cohorts without CPU/upload pacing, e.g. during a loading screen.
	 * May stall the calling render boundary. Does not discover unused assets or force admission.
	 */
	var Immediate = "immediate";
}
