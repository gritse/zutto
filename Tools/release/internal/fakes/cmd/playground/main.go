// playground makes a playground in a folder and prints how to open the tool on it:
//
//	go -C Tools/release run ./internal/fakes/cmd/playground <empty folder>
//	go -C Tools/release run ./internal/fakes/cmd/playground <folder> version 0.1.2
//
// The second commits a new MARKETING_VERSION on main and pushes it to both remotes.
// It builds the tool and the played programs into the folder. Nothing outside the
// folder is touched: the remotes are two bare repositories there, gh is played, and
// on Linux the Mac's tools and Sparkle's are played too.
package main

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"runtime"

	"github.com/gritse/zutto/Tools/release/internal/fakes/playground"
	"github.com/gritse/zutto/Tools/release/internal/run"
)

func main() {
	var err error

	switch {
	case len(os.Args) == 2:
		err = create(os.Args[1])
	case len(os.Args) == 4 && os.Args[2] == "version":
		var p *playground.Playground

		if p, err = playground.Open(os.Args[1]); err == nil {
			err = p.SetVersion(os.Args[3])
		}
	default:
		fmt.Fprintln(os.Stderr, "usage: playground <empty folder> | playground <folder> version <version>")
		os.Exit(2)
	}

	if err != nil {
		fmt.Fprintln(os.Stderr, "playground: "+err.Error())
		os.Exit(1)
	}
}

func create(dir string) error {
	dir, err := filepath.Abs(dir)

	if err != nil {
		return err
	}

	if entries, err := os.ReadDir(dir); err == nil && len(entries) > 0 {
		return fmt.Errorf("%s is not empty", dir)
	}

	tools := filepath.Join(dir, "tools")
	goTool := filepath.Join(runtime.GOROOT(), "bin", "go")

	for name, pkg := range map[string]string{"played": "./internal/fakes/cmd/played", "zutto-release": "."} {
		result := run.Exec{}.Run(context.Background(), run.Command{Argv: []string{goTool, "build", "-o", filepath.Join(tools, name), pkg}})

		if !result.OK() {
			return fmt.Errorf("go build %s: %s", pkg, result.Err)
		}
	}

	p, err := playground.New(dir, playground.Options{Played: filepath.Join(tools, "played"), Version: "0.1.1"})

	if err != nil {
		return err
	}

	script, err := p.Script(filepath.Join(tools, "zutto-release"))

	if err != nil {
		return err
	}

	fmt.Println("The playground is in " + dir + ": origin.git and github.git, the checkout work, gh played.")
	fmt.Println("Open the tool on it with:")
	fmt.Println("  " + script + " [--dry-run]")
	fmt.Println("A new MARKETING_VERSION on main, pushed to both remotes:")
	fmt.Println("  go -C Tools/release run ./internal/fakes/cmd/playground " + dir + " version 0.1.2")

	return nil
}
