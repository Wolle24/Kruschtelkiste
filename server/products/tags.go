package products

import "slices"

// groups turns categories of the database into the words people look for at home.
// The database has thousands of categories; only these become tags.
var groups = []struct {
	tag        string
	categories []string
}{
	{"Nudeln", []string{"en:pastas", "en:noodles"}},
	{"Reis", []string{"en:rices"}},
	{"Mehl", []string{"en:flours"}},
	{"Zucker", []string{"en:sugars"}},
	{"Backen", []string{"en:baking-powders", "en:yeast", "en:baking-mixes", "en:dessert-mixes", "en:cake-mixes"}},
	{"Müsli", []string{"en:breakfast-cereals", "en:mueslis"}},
	{"Brot", []string{"en:breads", "en:crispbreads"}},
	{"Marmelade", []string{"en:jams", "en:marmalades", "en:fruit-jellies"}},
	{"Honig", []string{"en:honeys"}},
	{"Aufstrich", []string{"en:sweet-spreads", "en:chocolate-spreads", "en:salted-spreads", "en:nut-butters"}},
	{"Süßigkeit", []string{"en:candies", "en:chocolates", "en:confectioneries", "en:gummi-candies", "en:chocolate-candies", "en:bars"}},
	{"Kekse", []string{"en:biscuits", "en:biscuits-and-cakes"}},
	{"Knabberzeug", []string{"en:salty-snacks", "en:crisps", "en:chips-and-fries"}},
	{"Nüsse", []string{"en:nuts"}},
	{"Milch", []string{"en:milks"}},
	{"Pflanzendrink", []string{"en:plant-based-milk-alternatives"}},
	{"Joghurt", []string{"en:yogurts"}},
	{"Käse", []string{"en:cheeses"}},
	{"Butter", []string{"en:butters", "en:margarines"}},
	{"Sahne", []string{"en:creams"}},
	{"Eier", []string{"en:eggs"}},
	{"Wurst", []string{"en:sausages", "en:prepared-meats", "en:hams"}},
	{"Fisch", []string{"en:fishes", "en:canned-fishes", "en:seafood"}},
	{"Konserve", []string{"en:canned-foods"}},
	{"Tomaten", []string{"en:tomatoes-and-their-products"}},
	{"Hülsenfrüchte", []string{"en:legumes"}},
	{"Suppe", []string{"en:soups", "en:broths", "en:bouillon-cubes"}},
	{"Soße", []string{"en:sauces"}},
	{"Öl", []string{"en:vegetable-oils"}},
	{"Essig", []string{"en:vinegars"}},
	{"Gewürz", []string{"en:spices", "en:salts", "en:aromatic-plants", "en:culinary-plants"}},
	{"Fertiggericht", []string{"en:meals"}},
	{"Tiefkühl", []string{"en:frozen-foods"}},
	{"Kaffee", []string{"en:coffees"}},
	{"Tee", []string{"en:teas", "en:herbal-teas"}},
	{"Kakao", []string{"en:cocoa-and-chocolate-powders", "en:cocoa-powders"}},
	{"Wasser", []string{"en:waters"}},
	{"Saft", []string{"en:fruit-juices", "en:juices-and-nectars"}},
	{"Limonade", []string{"en:sodas"}},
	{"Bier", []string{"en:beers"}},
	{"Wein", []string{"en:wines"}},
}

func tags(categories []string) []string {
	out := []string{}
	for _, g := range groups {
		if slices.ContainsFunc(g.categories, func(c string) bool { return slices.Contains(categories, c) }) {
			out = append(out, g.tag)
		}
	}
	return out
}
