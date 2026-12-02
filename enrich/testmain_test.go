package enrich

import (
	"os"
	"testing"

	"github.com/FernandesAI/RESENHEX-Vibecodex/db"
)

func TestMain(m *testing.M) {
	db.SuffixTestDatabase("enrich")
	os.Exit(m.Run())
}
