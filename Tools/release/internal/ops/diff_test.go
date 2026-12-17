package ops

import "testing"

func TestAChangedLineIsTakenOutThenPutIn(t *testing.T) {
	got := UnifiedDiff("a", "b", "one\ntwo\nthree\n", "one\nTWO\nthree\nfour\n")
	want := "--- a\n+++ b\n@@ -1,3 +1,4 @@\n one\n-two\n+TWO\n three\n+four\n"

	if got != want {
		t.Fatalf("%q", got)
	}

	if UnifiedDiff("a", "b", "same\n", "same\n") != "" {
		t.Fatal("the same texts differ")
	}

	if got := UnifiedDiff("a", "b", "", "new\n"); got != "--- a\n+++ b\n@@ -0,0 +1,1 @@\n+new\n" {
		t.Fatalf("%q", got)
	}
}
