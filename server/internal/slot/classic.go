package slot

// Символы классического слота, от дешёвых к дорогим.
const (
	Cherry Symbol = "cherry"
	Lemon  Symbol = "lemon"
	Orange Symbol = "orange"
	Plum   Symbol = "plum"
	Bell   Symbol = "bell"
	Bar    Symbol = "bar"
	Seven  Symbol = "seven"
)

// Classic — 3 барабана, одна линия выплат.
//
// Точные характеристики (перебор всех 25·24·23 = 13 800 комбинаций, TestStats):
// RTP 96,15 %, частота выигрышей 18,9 %, стандартное отклонение 5,5 ставки.
//
// RTP подгоняется двумя ручками: сколько раз символ стоит на каждой ленте
// и сколько он платит. Семёрка одна на первой и третьей ленте: три семёрки —
// 1 раз на 6 900 спинов. Одна вишня на первом барабане даёт большую часть
// мелких выигрышей и держит частоту выигрышей около 19 %.
// Одинаковые символы на ленте не стоят рядом (и через стык): так барабан
// выглядит живее, а TestClassicStrips это проверяет.
func Classic() *Machine {
	return &Machine{
		Strips: [][]Symbol{
			// 25: cherry 4, lemon 6, orange 5, plum 4, bell 3, bar 2, seven 1
			{Orange, Plum, Bar, Cherry, Orange, Plum, Lemon, Orange, Plum, Lemon, Cherry, Plum, Cherry, Lemon, Seven, Lemon, Orange, Lemon, Bell, Orange, Cherry, Bell, Lemon, Bar, Bell},
			// 24: cherry 3, lemon 5, orange 5, plum 4, bell 3, bar 2, seven 2
			{Orange, Lemon, Bar, Lemon, Bell, Cherry, Orange, Cherry, Bell, Plum, Cherry, Plum, Orange, Lemon, Plum, Lemon, Orange, Seven, Lemon, Orange, Seven, Bell, Plum, Bar},
			// 23: cherry 2, lemon 6, orange 5, plum 4, bell 3, bar 2, seven 1
			{Lemon, Bell, Lemon, Orange, Lemon, Plum, Bell, Orange, Plum, Seven, Bar, Lemon, Orange, Cherry, Orange, Lemon, Cherry, Bar, Plum, Bell, Orange, Lemon, Plum},
		},
		Paytable: []Pay{
			{Seven, 3, 300},
			{Bar, 3, 100},
			{Bell, 3, 50},
			{Plum, 3, 25},
			{Orange, 3, 15},
			{Lemon, 3, 8},
			{Cherry, 3, 20},
			{Cherry, 2, 5},
			{Cherry, 1, 2},
		},
		Bets: []int64{1, 5, 10, 50},
	}
}
