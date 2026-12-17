// Package snapshot is the snapshots the screens are tested with: the real
// repository's state as the plan read it, and its variations.
package snapshot

import (
	"time"

	"github.com/gritse/zutto/Tools/release/internal/appcast"
	"github.com/gritse/zutto/Tools/release/internal/github"
	"github.com/gritse/zutto/Tools/release/internal/ops"
	"github.com/gritse/zutto/Tools/release/internal/repo"
	"github.com/gritse/zutto/Tools/release/internal/settings"
)

// Commits of the snapshot.
const (
	Head   = "13369d56d9f919991464a24748d9e623afc461a4"
	V012   = "53b792ba4bf014e7b5929e225828653530c6123b"
	V011   = "02fb27e0d7b310702b4bc0806e2fb40eaf1497c6"
	V01    = "0a1b2c3d4e5f60718293a4b5c6d7e8f901234567"
	V03    = "3faa629d00000000000000000000000000000000"
	V02    = "2eee0000000000000000000000000000000000aa"
	Pages  = "e90c1315aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
	Object = "7a90000000000000000000000000000000000000"
)

func object(n byte) string {
	b := []byte(Object)
	b[3] = '0' + n

	return string(b)
}

// Today is the real repository on 2026-12-17, with MARKETING_VERSION 0.1.4 at main's
// head: v0.1.3 a prerelease with a finished run, v0.1.2 the latest and the stable
// slot, v0.2 and v0.3 in the checkout alone.
func Today() ops.Snapshot {
	read := time.Date(2026, 12, 17, 18, 0, 0, 0, time.UTC)
	tags := map[string]repo.TagRef{
		"v0.1.3": {Object: object(3), Commit: Head},
		"v0.1.2": {Object: object(2), Commit: V012},
		"v0.1.1": {Object: object(1), Commit: V011},
		"v0.1":   {Object: object(0), Commit: V01},
	}
	heads := map[string]string{"main": Head, "gh-pages": Pages}
	copyTags := func() map[string]repo.TagRef {
		copied := map[string]repo.TagRef{}

		for name, ref := range tags {
			copied[name] = ref
		}

		return copied
	}

	local := []repo.LocalTag{
		{Name: "v0.1.3", Object: object(3), Commit: Head},
		{Name: "v0.1.2", Object: object(2), Commit: V012},
		{Name: "v0.1.1", Object: object(1), Commit: V011},
		{Name: "v0.1", Object: object(0), Commit: V01},
		{Name: "v0.3", Object: V03, Commit: V03},
		{Name: "v0.2", Object: V02, Commit: V02},
	}

	return ops.Snapshot{
		Settings:   settings.Production(),
		Repository: "/Users/maintainer/zutto",
		Branch:     "main",
		Read:       read,
		Head:       Head,
		Version:    "0.1.4",
		Local:      local,
		Origin: ops.RemoteState{Name: "origin", URL: "https://example.com/zutto.git", PushURL: "https://example.com/zutto.git", Reached: true,
			Refs: repo.Refs{Heads: copyMap(heads), Tags: copyTags()}},
		GitHub: ops.RemoteState{Name: "github", URL: "git@github.com:gritse/zutto.git", PushURL: "git@github.com:gritse/zutto.git", Reached: true,
			Refs: repo.Refs{Heads: copyMap(heads), Tags: copyTags()}},
		Releases: []github.Release{
			{TagName: "v0.1.3", Name: "Zutto 0.1.3", IsPrerelease: true, PublishedAt: read.Add(-time.Hour)},
			{TagName: "v0.1.2", Name: "Zutto 0.1.2", IsLatest: true, PublishedAt: read.Add(-25 * time.Hour)},
			{TagName: "v0.1.1", Name: "Zutto 0.1.1", PublishedAt: read.Add(-72 * time.Hour)},
			{TagName: "v0.1", Name: "Zutto 0.1", PublishedAt: read.Add(-74 * time.Hour)},
		},
		Runs: []github.Run{
			{DatabaseID: 3, HeadBranch: "v0.1.3", HeadSha: Head, Status: "completed", Conclusion: "success", CreatedAt: read.Add(-70 * time.Minute), URL: "https://github.com/gritse/zutto/actions/runs/3"},
			{DatabaseID: 2, HeadBranch: "v0.1.3", HeadSha: "73ac5b993bc8dbb0021f708094b0f27e84a97b2f", Status: "completed", Conclusion: "failure", CreatedAt: read.Add(-2 * time.Hour)},
			{DatabaseID: 1, HeadBranch: "v0.1.2", HeadSha: V012, Status: "completed", Conclusion: "success", CreatedAt: read.Add(-25 * time.Hour)},
		},
		Pages: ops.PagesState{
			Pages:   repo.Pages{Relation: repo.Same, Origin: Pages, GitHub: Pages},
			HasFeed: true,
			Feed: appcast.Feed{BundleID: "com.secfolder.Zutto", Entries: []appcast.Entry{{
				Version: "0.1.2", Build: 4, MinimumSystem: "27.0",
				URL:       "https://github.com/gritse/zutto/releases/download/v0.1.2/Zutto-0.1.2.zip",
				Signature: "8YOYKuTzAWAPBOvxSM8iVR2nq25fp7XtbWBwmt77dQM2g3RHZYMf5vB+HD93ijVhBRG5heC2hZnmqLNiN5QaDA==",
				Length:    13643617, Date: "Wed, 16 Dec 2026 18:07:32 +0000",
			}}},
		},
	}
}

func copyMap(m map[string]string) map[string]string {
	copied := map[string]string{}

	for key, value := range m {
		copied[key] = value
	}

	return copied
}

// Tagged is Today after v0.1.4 was tagged and pushed to both remotes, with no run.
func Tagged() ops.Snapshot {
	s := Today()
	ref := repo.TagRef{Object: object(4), Commit: Head}
	s.Local = append([]repo.LocalTag{{Name: "v0.1.4", Object: ref.Object, Commit: Head}}, s.Local...)
	s.Origin.Refs.Tags["v0.1.4"] = ref
	s.GitHub.Refs.Tags["v0.1.4"] = ref

	return s
}
