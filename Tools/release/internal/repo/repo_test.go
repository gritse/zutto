package repo

import (
	"reflect"
	"strings"
	"testing"
)

func TestTheArgumentLists(t *testing.T) {
	cases := map[string]string{
		Head("/r", "main").String():                                  "git -C /r rev-parse --verify --quiet refs/heads/main^{commit}",
		Tags("/r").String():                                          "git -C /r for-each-ref --format=%(refname:strip=2)%09%(objectname)%09%(*objectname) refs/tags",
		LsRemote("/r", "origin").String():                            "git -C /r ls-remote origin",
		LsRemote("/r", "github", "refs/tags/v1").String():            "git -C /r ls-remote github refs/tags/v1",
		Show("/r", "abc", "Zutto.xcodeproj/project.xcproj").String(): "git -C /r show abc:Zutto.xcodeproj/project.xcproj",
		URL("/r", "github", false).String():                          "git -C /r remote get-url github",
		URL("/r", "github", true).String():                           "git -C /r remote get-url --push github",
		MakeTag("/r", "v0.1.4", "0.1.4", "abc").String():             "git -C /r tag -s -m 'Zutto 0.1.4' v0.1.4 abc",
		PushTag("/r", "origin", "v0.1.4").String():                   "git -C /r push --quiet origin refs/tags/v0.1.4:refs/tags/v0.1.4",
		DeleteRemoteTag("/r", "origin", "v0.1.4").String():           "git -C /r push --quiet --delete origin refs/tags/v0.1.4",
		DeleteTag("/r", "v0.1.4").String():                           "git -C /r tag -d v0.1.4",
		InitCache("/c").String():                                     "git init --quiet --initial-branch=gh-pages /c",
		FetchPages("/c", "u", "github").String():                     "git -C /c fetch --quiet --no-tags u +refs/heads/gh-pages:refs/remotes/github/gh-pages",
		Commit("/c", "Roll out Zutto 0.1.3").String():                "git -C /c commit --quiet -S -m 'Roll out Zutto 0.1.3'",
		PushPages("/c", "u", "abc").String():                         "git -C /c push --quiet u abc:refs/heads/gh-pages",
	}

	for got, want := range cases {
		if got != want {
			t.Errorf("\n got %s\nwant %s", got, want)
		}
	}

	if !MakeTag("/r", "t", "v", "c").Terminal || !Commit("/c", "m").Terminal {
		t.Fatal("signing is not lent the terminal")
	}

	for _, c := range []struct {
		name   string
		writes bool
	}{{"tag", MakeTag("/r", "t", "v", "c").Writes}, {"push", PushTag("/r", "o", "t").Writes}, {"delete on a remote", DeleteRemoteTag("/r", "o", "t").Writes}, {"delete", DeleteTag("/r", "t").Writes}, {"commit", Commit("/c", "m").Writes}, {"push pages", PushPages("/c", "u", "x").Writes}} {
		if !c.writes {
			t.Errorf("%s is not marked as writing", c.name)
		}
	}

	for _, command := range append(SetCache("/c", "x"), append(ResetCache("/c", "x"), FetchPages("/c", "u", "o"), InitCache("/c"), LsRemote("/r", "o"))...) {
		if command.Writes {
			t.Errorf("%s is marked as writing", command)
		}
	}
}

func TestLsRemoteWithPeeledTags(t *testing.T) {
	out := strings.Join([]string{
		"13369d5aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\tHEAD",
		"13369d5aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\trefs/heads/main",
		"e90c131aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\trefs/heads/gh-pages",
		"1111111aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\trefs/tags/v0.1.3",
		"13369d5aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\trefs/tags/v0.1.3^{}",
		"2222222aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\trefs/tags/light",
		"",
	}, "\n")
	refs := ParseLsRemote(out)

	if refs.Heads["main"] != "13369d5aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" || refs.Heads["gh-pages"] != "e90c131aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" {
		t.Fatal(refs.Heads)
	}

	if refs.Tags["v0.1.3"] != (TagRef{Object: "1111111aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", Commit: "13369d5aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}) {
		t.Fatal(refs.Tags["v0.1.3"])
	}

	if refs.Tags["light"].Object != refs.Tags["light"].Commit || len(refs.Tags) != 2 {
		t.Fatal(refs.Tags)
	}

	if !reflect.DeepEqual(refs.TagNames(), []string{"light", "v0.1.3"}) {
		t.Fatal(refs.TagNames())
	}
}

func TestTagsOfTheCheckout(t *testing.T) {
	tags := ParseTags("v0.1.3\t111\t133\nlight\t222\t\n\n")

	if !reflect.DeepEqual(tags, []LocalTag{{"v0.1.3", "111", "133"}, {"light", "222", "222"}}) {
		t.Fatal(tags)
	}
}

func TestTheGitHubAddressInItsThreeForms(t *testing.T) {
	for _, url := range []string{
		"https://github.com/gritse/zutto", "https://github.com/gritse/zutto.git", "https://github.com/gritse/zutto/",
		"git@github.com:gritse/zutto.git", "git@github.com:gritse/zutto", "ssh://git@github.com/gritse/zutto.git",
	} {
		if got, ok := GitHubRepository(url); !ok || got != "gritse/zutto" {
			t.Errorf("%s: %q %v", url, got, ok)
		}
	}

	for _, url := range []string{"https://example.com/gritse/zutto", "https://github.com/gritse", "/srv/zutto.git", "https://github.com.evil/gritse/zutto", "git@github.com:gritse/zutto/x"} {
		if got, ok := GitHubRepository(url); ok {
			t.Errorf("%s was taken as %s", url, got)
		}
	}
}

func TestARelativeAddressIsTheCheckouts(t *testing.T) {
	if got := Resolve("/p/work", "../origin.git"); got != "/p/origin.git" {
		t.Fatal(got)
	}

	if got := Resolve("/p/work", "https://github.com/a/b"); got != "https://github.com/a/b" {
		t.Fatal(got)
	}
}

func TestTheBaseOfEachRelation(t *testing.T) {
	cases := []struct {
		pages  Pages
		base   string
		behind []string
	}{
		{Pages{Same, "a", "a"}, "a", nil},
		{Pages{None, "", ""}, "", nil},
		{Pages{OnlyOrigin, "a", ""}, "a", []string{"github"}},
		{Pages{OnlyGitHub, "", "b"}, "b", []string{"origin"}},
		{Pages{OriginBehind, "a", "b"}, "b", []string{"origin"}},
		{Pages{GitHubBehind, "a", "b"}, "a", []string{"github"}},
		{Pages{Diverged, "a", "b"}, "", nil},
	}

	for _, c := range cases {
		if c.pages.Base() != c.base || !reflect.DeepEqual(c.pages.Behind(), c.behind) {
			t.Errorf("%v: %q %v", c.pages.Relation, c.pages.Base(), c.pages.Behind())
		}
	}
}
