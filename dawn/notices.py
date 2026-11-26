# Writes the licenses of the third-party projects compiled into the libraries dawn/build.sh built.
#
# usage: notices.py <source> <build> <output> <target>...
#
# CMake describes the build in <build>/.cmake/api, which build.sh asks for before it configures. From that
# description this takes every build target the given ones depend on, and every folder under third_party/ that
# those targets compile sources from or search for headers. Each such folder is one project. Its license files
# are the ones in its top folder and in its src/ folder, where Dawn keeps the project's own checkout.
# A project with no license file is an error, so a dependency can't go into a release without its notice.
import json
import pathlib
import re
import sys

LICENSE_NAME = re.compile(r"(licen[sc]e|copying|notice|thirdpartynotices|unlicense)", re.IGNORECASE)


def main(source, build, output, *wanted):
    source = pathlib.Path(source).resolve()
    reply = pathlib.Path(build) / ".cmake/api/v1/reply"
    index = json.loads(max(reply.glob("index-*.json")).read_text())
    model = json.loads((reply / index["reply"]["codemodel-v2"]["jsonFile"]).read_text())
    # Visual Studio describes several configurations and Ninja one. The build is always Release.
    configurations = {c["name"]: c for c in model["configurations"]}
    configuration = configurations.get("Release") or next(iter(configurations.values()))
    files = {t["id"]: t["jsonFile"] for t in configuration["targets"]}
    names = {t["name"]: t["id"] for t in configuration["targets"]}

    projects = set()
    seen = set()
    pending = [names[name] for name in wanted]
    while pending:
        identifier = pending.pop()
        if identifier in seen:
            continue
        seen.add(identifier)
        target = json.loads((reply / files[identifier]).read_text())
        paths = [target["paths"]["source"]] + [s["path"] for s in target.get("sources", [])]
        for group in target.get("compileGroups", []):
            paths += [include["path"] for include in group.get("includes", [])]
        for path in paths:
            # Paths inside the source tree are relative to it, and joining leaves an absolute one as it is.
            try:
                parts = (source / path).resolve().relative_to(source).parts
            except ValueError:
                continue
            if len(parts) > 1 and parts[0] == "third_party" and (source / "third_party" / parts[1]).is_dir():
                projects.add(parts[1])
        pending += [d["id"] for d in target.get("dependencies", [])]

    sections = []
    for project in sorted(projects, key=str.lower):
        folder = source / "third_party" / project
        licenses = [f for d in (folder, folder / "src") if d.is_dir()
                    for f in sorted(d.iterdir()) if f.is_file() and LICENSE_NAME.match(f.name)]
        if not licenses:
            sys.exit(f"dawn: third_party/{project} is compiled into the library and has no license file")
        texts = []
        for file in licenses:
            text = file.read_text(encoding="utf-8", errors="replace").replace("\r\n", "\n").strip()
            if text not in texts:
                texts.append(text)
        rule = "=" * 80
        sections.append(f"{rule}\n{project}\n{rule}\n\n" + "\n\n".join(texts) + "\n")

    header = ("The libraries in this folder contain code from the projects below, in addition to Dawn's own, which\n"
              "is under the license in the LICENSE file. Each project's license follows its name.\n")
    with open(output, "w", encoding="utf-8", newline="\n") as file:
        file.write("\n".join([header] + sections))
    print(f"dawn: collected notices for {', '.join(sorted(projects, key=str.lower)) or 'no projects'}")


main(*sys.argv[1:])
