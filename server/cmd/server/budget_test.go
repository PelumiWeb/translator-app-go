package main

import (
	"strings"
	"testing"
	"time"

	"github.com/PelumiWeb/translator-app-go/server/internal/budget"
	"github.com/PelumiWeb/translator-app-go/server/internal/config"
)

func TestBudgets(t *testing.T) {
	engines, err := budgets(config.Config{BudgetFish: "12.50", BudgetGroq: "0"})
	if err != nil {
		t.Fatal(err)
	}
	for name, want := range map[string]float64{"fish": 12.5, "groq": 0, "azure": defaultBudgetTranslate, "google": defaultBudgetTranslate} {
		if got := engines[name].LimitUSD; got != want {
			t.Errorf("%s: $%v, want $%v", name, got, want)
		}
	}
	for _, bad := range []string{"$20", "-1", "NaN", "Inf", "twenty"} {
		if _, err := budgets(config.Config{BudgetTranslate: bad}); err == nil {
			t.Errorf("BUDGET_TRANSLATE_USD=%s was accepted", bad)
		}
	}
}

func TestWriteSpending(t *testing.T) {
	engines, err := budgets(config.Config{})
	if err != nil {
		t.Fatal(err)
	}
	var out strings.Builder
	month := time.Date(2027, 1, 1, 0, 0, 0, 0, time.UTC)
	if err := writeSpending(&out, []budget.Use{{Engine: "fish", Month: month, Units: 100_000}}, engines); err != nil {
		t.Fatal(err)
	}
	if want := "2027-01  Fish Audio                 $1.50 of $20.00  (100000 bytes)\n"; !strings.HasPrefix(out.String(), want) {
		t.Errorf("printed %q, want it to start %q", out.String(), want)
	}
}
