"""Execute the documented first-use path outside the Dart workspace.

With --local, use the packages of this checkout instead of the published ones.
"""

from pathlib import Path
import re
import subprocess
import sys
import tempfile

DOCS = Path(__file__).resolve().parents[1]
PAGES = DOCS / "src/pages"
FIXTURE = DOCS / "examples/developer-guide"
QUICKSTART_FILES = {
    "pubspec.yaml", "schema.graphql", "build.yaml",
    "lib/graphql/viewer.graphql", "lib/main.dart",
}


def file_blocks(page):
    return dict(re.findall(
        r'<span class="filename">([^<]+)</span>\s+'
        r'(?:<!--[^>]*-->\s+)?```(?:yaml|graphql|dart)\n(.*?)\n```',
        page, re.DOTALL,
    ))


def check_recipe_copies():
    count = 0
    for page in PAGES.rglob("*.md"):
        for name, code in re.findall(
            r'<!-- example: ([^ ]+) -->\s+```\w+\n(.*?)\n```',
            page.read_text(), re.DOTALL,
        ):
            expected = (FIXTURE / name).read_text().strip()
            if code.strip() != expected:
                raise ValueError(f"{page}: example differs from {name}")
            count += 1
    if count < 2:
        raise ValueError("Expected the scalar and GitHub recipe copies")


def run(package, *args):
    print("+ dart " + " ".join(args), flush=True)
    subprocess.run(["dart", *args], cwd=package, check=True)


def local_packages(pubspec):
    """Add this checkout's version of each Dartpollo package that the pubspec uses."""
    return pubspec + "\ndependency_overrides:\n" + "".join(
        f"  {name}: {{path: {DOCS.parent / 'packages' / name}}}\n"
        for name in ("dartpollo", "dartpollo_annotation", "dartpollo_generator")
        if name == "dartpollo_annotation" or f"\n  {name}:" in pubspec
    )


def main():
    local = sys.argv[1:] == ["--local"]
    check_recipe_copies()
    files = file_blocks((PAGES / "getting-started.md").read_text())
    if set(files) != QUICKSTART_FILES:
        raise ValueError(f"Expected exactly the five quickstart files, got {set(files)}")
    if "dependency_overrides" in files["pubspec.yaml"]:
        raise ValueError("The published quickstart must not use dependency overrides")

    with tempfile.TemporaryDirectory(prefix="dartpollo-docs-") as directory:
        package = Path(directory)
        for name, code in files.items():
            target = package / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text((local_packages(code) if local and name == "pubspec.yaml" else code) + "\n")
        run(package, "pub", "get")
        run(package, "run", "build_runner", "build")
        run(package, "analyze", "--fatal-infos")
        output = subprocess.check_output(
            ["dart", "run", "lib/main.dart"], cwd=package, text=True,
        ).strip()
        if output != "octocat":
            raise ValueError(f"Quickstart output: expected octocat, got {output!r}")
        print("Quickstart printed octocat", flush=True)

        # Compile each documented client alternative against the same Viewer input.
        # Each documented pubspec is checked on its own. Separate resolutions are also necessary:
        # the published 0.2.0 cannot be installed together with graphql 5.2.x.
        header = files["pubspec.yaml"].split("\ndependencies:", 1)[0]
        for page_name, entry in [("graphql-client.md", "lib/github.dart"),
                                 ("dartpollo-client.md", "lib/main.dart")]:
            blocks = file_blocks((PAGES / page_name).read_text())
            pubspec = header + "\n" + blocks["pubspec.yaml"] + "\n"
            (package / "pubspec.yaml").write_text(local_packages(pubspec) if local else pubspec)
            (package / "lib/github.dart").unlink(missing_ok=True)
            (package / entry).write_text(blocks[entry] + "\n")
            if page_name == "dartpollo-client.md":
                (package / "build.yaml").write_text(
                    files["build.yaml"].replace("generate_helpers: false", "generate_helpers: true") + "\n"
                )
            run(package, "pub", "get")
            # The quickstart above ran the documented command. These builds only need its output,
            # and compiling the builders to machine code takes longer than the build itself.
            run(package, "run", "build_runner", "build", "--force-jit")
            run(package, "analyze", "--fatal-infos")
        if local:
            # The package of this checkout can have both clients. It still holds the Dartpollo one.
            pubspec = (package / "pubspec.yaml").read_text()
            (package / "pubspec.yaml").write_text(
                pubspec.replace("\ndependencies:\n", "\ndependencies:\n  graphql: ^5.2.4\n", 1))
            blocks = file_blocks((PAGES / "graphql-client.md").read_text())
            (package / "lib/github.dart").write_text(blocks["lib/github.dart"] + "\n")
            run(package, "pub", "get")
            run(package, "analyze", "--fatal-infos")
        print(f"{'Local' if local else 'Published'} quickstart and both client programs verified (no endpoint calls)")


if __name__ == "__main__":
    main()
