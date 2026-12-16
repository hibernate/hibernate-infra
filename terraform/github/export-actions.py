"""Export Hibernate's organization Actions configuration using an authenticated gh CLI."""

import json
import subprocess
import sys


def get(path, *, paginate=False):
    args = ["gh", "api", f"orgs/hibernate/actions/{path}"]
    if paginate:
        args += ["--paginate", "--slurp"]
    return json.loads(subprocess.check_output(args))


def export():
    permissions = get("permissions")
    actions = {key: permissions[key] for key in ("allowed_actions", "sha_pinning_required")}
    if actions["allowed_actions"] == "selected":
        actions["selected_actions"] = get("permissions/selected-actions")
    actions["approval_policy"] = get("permissions/fork-pr-contributor-approval")["approval_policy"]
    actions["private_forks"] = get("permissions/fork-pr-workflows-private-repos")
    actions["workflow"] = get("permissions/workflow")
    variables = {}
    for page in get("variables?per_page=100", paginate=True):
        for item in page["variables"]:
            name = item["name"]
            variable = {key: item[key] for key in ("value", "visibility")}
            if variable["visibility"] == "selected":
                pages = get(f"variables/{name}/repositories?per_page=100", paginate=True)
                variable["selected_repository_ids"] = sorted(
                    repo["id"] for page in pages for repo in page["repositories"]
                )
            variables[name] = variable
    actions["variables"] = variables
    return {"actions": actions}


if __name__ == "__main__":
    json.dump(export(), sys.stdout, indent=2, sort_keys=True)
    print()
