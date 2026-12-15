extends RefCounted

## Conservative first-pass profile for Android/iOS and browser exports.
## Desktop keeps the original visuals unless the QA flag is supplied.
static func enabled() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("web") \
		or "--mobile-profile" in OS.get_cmdline_user_args()
