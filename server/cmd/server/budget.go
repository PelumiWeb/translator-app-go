package main

import (
	"fmt"
	"io"
	"math"
	"strconv"
	"strings"

	"github.com/PelumiWeb/translator-app-go/server/internal/budget"
	"github.com/PelumiWeb/translator-app-go/server/internal/config"
)

// The engines' prices, checked on 2026-12-27 (ADR 0039). A budget is only as
// right as these: when an engine changes its price, change it here.
var prices = map[string]budget.Engine{
	"fish":   {Name: "fish", Label: "Fish Audio", Unit: "bytes", PriceUSD: 15.0 / 1e6},
	"azure":  {Name: "azure", Label: "Azure AI Translator", Unit: "characters", PriceUSD: 10.0 / 1e6},
	"google": {Name: "google", Label: "Google Cloud Translation", Unit: "characters", PriceUSD: 20.0 / 1e6},
	"groq":   {Name: "groq", Label: "Groq", Unit: "seconds", PriceUSD: 0.111 / 3600},
}

// What a month may cost when no budget is set: small, so that a paid key
// put on the machine without one cannot run up a bill.
const (
	defaultBudgetFish      = 20
	defaultBudgetTranslate = 20 // what the free tier's 2 million characters are worth
	defaultBudgetGroq      = 5
)

// budgets are the paid engines with their limits, by name.
func budgets(cfg config.Config) (map[string]budget.Engine, error) {
	engines := make(map[string]budget.Engine, len(prices))
	for _, e := range prices {
		setting, value, fallback := "BUDGET_TRANSLATE_USD", cfg.BudgetTranslate, float64(defaultBudgetTranslate)
		switch e.Name {
		case "fish":
			setting, value, fallback = "BUDGET_FISH_USD", cfg.BudgetFish, defaultBudgetFish
		case "groq":
			setting, value, fallback = "BUDGET_GROQ_USD", cfg.BudgetGroq, defaultBudgetGroq
		}
		e.LimitUSD = fallback
		if value != "" {
			usd, err := strconv.ParseFloat(value, 64)
			if err != nil || usd < 0 || math.IsInf(usd, 0) || math.IsNaN(usd) {
				return nil, fmt.Errorf("%s=%q: want US dollars a month, such as 25", setting, value)
			}
			e.LimitUSD = usd
		}
		engines[e.Name] = e
	}
	return engines, nil
}

// freeModel says whether a Fish Audio model costs nothing, as they name
// their free ones. There is then nothing to keep a budget for.
func freeModel(model string) bool {
	return strings.HasSuffix(model, "-free")
}

// writeSpending prints what each engine was sent and what that costs at the
// paid prices, for a terminal.
func writeSpending(out io.Writer, uses []budget.Use, engines map[string]budget.Engine) error {
	if len(uses) == 0 {
		_, err := fmt.Fprintln(out, "nothing counted in the last three months")
		return err
	}
	var b strings.Builder
	for _, u := range uses {
		e, ok := engines[u.Engine]
		if !ok {
			fmt.Fprintf(&b, "%s  %-26s %d units\n", u.Month.Format("2006-01"), u.Engine, u.Units)
			continue
		}
		fmt.Fprintf(&b, "%s  %-26s $%.2f of $%.2f  (%d %s)\n",
			u.Month.Format("2006-01"), e.Label, float64(u.Units)*e.PriceUSD, e.LimitUSD, u.Units, e.Unit)
	}
	b.WriteString("at the paid prices, whether or not the engine is on a free plan; the limits are today's settings\n")
	_, err := io.WriteString(out, b.String())
	return err
}
