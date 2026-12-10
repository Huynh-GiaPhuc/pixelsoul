extends RefCounted

enum Pattern { LINE, RING, MARK, RUSH, POOL, SHIELD, HASTE, RETREAT, COUNTER, BLINK }
enum Effect { NONE, SLOW, ROOT }

# Attack data is ordered as name, pattern, trigger distance, reach/radius,
# half width (for a line), warning seconds, damage and optional status.
const ROSTER := [
	[
		["Lính Gác Cúi Đầu", ["Đâm giáo", Pattern.LINE, 100, 119, 12, 0.53, 10], ["Quét ngang", Pattern.RING, 78, 83, 0, 0.68, 12]],
		["Kẻ Mang Gương", ["Khiên gương", Pattern.SHIELD, 150, 38, 0, 0.50, 0], ["Tia phản chiếu", Pattern.LINE, 190, 225, 15, 0.72, 12]],
		["Tu Sĩ Chuông Nứt", ["Chuông vỡ", Pattern.RING, 97, 103, 0, 0.62, 10], ["Hồi chuông thúc quân", Pattern.HASTE, 188, 175, 0, 0.70, 0]],
	],
	[
		["Kẻ Giữ Túi Vàng", ["Húc vai", Pattern.RUSH, 132, 148, 22, 0.66, 11], ["Xu nóng", Pattern.MARK, 160, 51, 0, 0.70, 10]],
		["Thợ Đúc Xích", ["Quét xích", Pattern.LINE, 130, 148, 34, 0.65, 12], ["Vũng kim loại nóng", Pattern.POOL, 167, 55, 0, 0.78, 7]],
		["Kẻ Nhặt Tro", ["Ném than", Pattern.MARK, 184, 40, 0, 0.61, 10], ["Giật lùi", Pattern.RETREAT, 112, 79, 0, 0.43, 0]],
	],
	[
		["Tu Sĩ Băng Nứt", ["Chém băng", Pattern.LINE, 99, 116, 25, 0.60, 11], ["Sương đóng băng", Pattern.POOL, 147, 56, 0, 0.77, 6, Effect.SLOW]],
		["Kẻ Mang Than", ["Lao than", Pattern.RUSH, 151, 172, 18, 0.62, 12], ["Bùng than", Pattern.RING, 91, 104, 0, 0.72, 14]],
		["Kiếm Đồ Tĩnh Lặng", ["Phản kích", Pattern.COUNTER, 113, 111, 28, 0.81, 14], ["Đường kiếm tĩnh", Pattern.LINE, 116, 137, 16, 0.53, 11]],
	],
	[
		["Kẻ Vô Danh Nhạt Nhòa", ["Lướt sườn", Pattern.BLINK, 131, 85, 0, 0.62, 0], ["Cào nhanh", Pattern.RING, 70, 75, 0, 0.44, 10]],
		["Họa Đồ Mực Đen", ["Phóng mực", Pattern.LINE, 171, 206, 18, 0.63, 10], ["Vũng mực", Pattern.POOL, 176, 57, 0, 0.78, 5, Effect.SLOW]],
		["Bóng Trong Gương", ["Đổi bóng", Pattern.BLINK, 160, 64, 0, 0.69, 0], ["Chém ảnh", Pattern.LINE, 123, 146, 22, 0.55, 13]],
	],
	[
		["Kẻ Bám Xiềng", ["Quét xiềng", Pattern.LINE, 138, 151, 25, 0.64, 11], ["Khóa chân", Pattern.MARK, 156, 45, 0, 0.73, 7, Effect.ROOT]],
		["Gai Nhung", ["Đâm gai", Pattern.LINE, 104, 123, 14, 0.50, 11], ["Ổ gai", Pattern.POOL, 139, 48, 0, 0.69, 7]],
		["Kẻ Cầm Đèn Lạnh", ["Tia đèn lạnh", Pattern.LINE, 190, 220, 22, 0.71, 12], ["Quầng giá", Pattern.RING, 104, 117, 0, 0.73, 7, Effect.SLOW]],
	],
	[
		["Khẩu Phần Xác Khô", ["Vồ", Pattern.RUSH, 123, 143, 17, 0.51, 10], ["Cắn", Pattern.RING, 65, 68, 0, 0.46, 12]],
		["Kẻ Khạc Dịch Chua", ["Phun dịch chua", Pattern.LINE, 158, 184, 26, 0.66, 10], ["Vũng axit", Pattern.POOL, 159, 60, 0, 0.81, 7]],
		["Kẻ Ăn Xương", ["Quét xương", Pattern.LINE, 111, 128, 41, 0.69, 12], ["Dậm đất", Pattern.RING, 110, 125, 0, 0.82, 14]],
	],
	[
		["Lính Gác Ngủ Gật", ["Vung kích", Pattern.LINE, 124, 142, 23, 0.72, 11], ["Giật mình", Pattern.RING, 100, 111, 0, 0.85, 14]],
		["Giáp Dây Cót", ["Lao dây cót", Pattern.RUSH, 159, 184, 23, 0.70, 12], ["Quay chém", Pattern.RING, 98, 105, 0, 0.63, 12]],
		["Kẻ Đếm Nhịp", ["Vòng trì nhịp", Pattern.MARK, 173, 64, 0, 0.74, 6, Effect.SLOW], ["Sóng chuông", Pattern.RING, 116, 137, 0, 0.84, 12]],
	],
]

const SPEED := [111.0, 83.0, 96.0]
const HEALTH := [40, 53, 44]
const HEIGHT := [69.0, 84.0, 73.0]
const WARNING_COLORS := ["ff8971", "f5c67f", "ff8662", "e9b071", "eeab63",
	"9fd9fb", "e4c276", "b9dcdf", "9fd9fb", "ceabf8"]


static func profile(theme: int, variant: int) -> Dictionary:
	var row: Array = ROSTER[theme][variant]
	return {
		"title": row[0], "hp": HEALTH[variant], "speed": SPEED[variant],
		"recovery": [0.86, 1.06, 0.99][variant], "radius": [20.0, 25.0, 21.0][variant],
		"height": HEIGHT[variant], "skills": [_skill(row[1]), _skill(row[2])],
	}


static func _skill(values: Array) -> Dictionary:
	return {
		"title": values[0], "pattern": values[1], "trigger": float(values[2]),
		"reach": float(values[3]), "width": float(values[4]), "windup": float(values[5]),
		"damage": int(values[6]), "effect": values[7] if values.size() > 7 else Effect.NONE,
	}


static func warning_color(pattern: int) -> Color:
	return Color("#" + WARNING_COLORS[pattern])
