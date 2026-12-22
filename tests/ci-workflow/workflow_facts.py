"""Prints facts about a GitHub Actions workflow, one per line, for test_ci_workflow.sh.

Parses with PyYAML (requirements-dev.txt). Output lines:
  trigger <name> [branches...]
  job <id>
  run <job> <command>
  uses <job> <ref>
  with <job> <action> <key> <value>
  permission <scope> <level>
"""

import sys

try:
    import yaml
except ImportError:
    sys.exit("PyYAML is not installed; run `just bootstrap`")


def main(path):
    with open(path, encoding="utf-8") as fh:
        wf = yaml.safe_load(fh)
    # PyYAML (YAML 1.1) reads the bare key `on` as boolean True.
    triggers = wf.get("on", wf.get(True)) or {}
    if isinstance(triggers, str):
        triggers = {triggers: None}
    for name, cfg in triggers.items():
        branches = (cfg or {}).get("branches", []) if isinstance(cfg, dict) else []
        print("trigger", name, *branches)
    for scope, level in (wf.get("permissions") or {}).items():
        print("permission", scope, level)
    for job_id, job in (wf.get("jobs") or {}).items():
        print("job", job_id)
        for step in job.get("steps", []):
            if "run" in step:
                print("run", job_id, step["run"].strip())
            if "uses" in step:
                print("uses", job_id, step["uses"])
                action = step["uses"].split("@", 1)[0]
                for key, value in (step.get("with") or {}).items():
                    print("with", job_id, action, key, value)


if __name__ == "__main__":
    main(sys.argv[1])
