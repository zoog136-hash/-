extends RefCounted
## Why the last card result (카드 뽑기 / 합성 결과) fell back from the original
## window to the TWILIGHT CardRevealStage: "<window>:<code>[:<member>][:<detail>]",
## "" while the original windows open. The phone performance report carries
## it (frame_hitch_probe alive_fields "card_fallback"): a user saw the fallback
## stage on the phone (523.1335) while the original window opens on desktop.
static var last: String = ""
