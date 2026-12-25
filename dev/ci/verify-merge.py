"""Decide whether the protected PR already tested this exact push."""
import json
import os
import subprocess
from pathlib import Path

# Names are the required GitHub Actions contexts on main. Bind them to
# their workflows as well, so a different job of the same name cannot count.
REQUIRED = {
    "pr-checks": ["pull request checks"],
    "pr-lint": ["lint changed R files"],
    "tests": ["tests", "container"] + [
        f"source ({part})" for part in ("1", "2", "3", "4", "guides")
    ],
    "R-CMD-check": ["ubuntu-latest (R release)", "ubuntu-latest (R oldrel-1)"],
    "R-CMD-check-macos": ["macOS (R release)"],
    "wider-checks": ["ubuntu-latest (R 4.1)", "windows-latest (R release)", "SQLite and PDF tests"],
    "cran-check": [f"as CRAN, {os_name}-latest (R {version})"
                   for os_name in ("ubuntu", "windows") for version in ("release", "devel")],
    "cran-macos-release": ["as CRAN, macos-26-intel (R release)"],
    "cran-macos-devel": ["as CRAN, macos-26-intel (R devel)"],
}


def api(path):
    repo = os.environ["GITHUB_REPOSITORY"]
    result = subprocess.run(["gh", "api", f"repos/{repo}/{path}"], check=True,
                            timeout=30, capture_output=True, text=True)
    return json.loads(result.stdout)


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def verify(sha, before, branch, read=api):
    commit = read(f"commits/{sha}")
    require(commit["sha"] == sha and commit["parents"][0]["sha"] == before,
            "The push is not a single merge on the previous tip.")
    prs = [p for p in read(f"commits/{sha}/pulls")
           if p["merged_at"] and p["merge_commit_sha"] == sha and
           p["base"]["ref"] == branch and p["base"]["sha"] == before]
    require(len(prs) == 1, "No unique merged PR on the previous tip.")
    pr = prs[0]
    head = pr["head"]["sha"]
    tree = commit["commit"]["tree"]["sha"]
    require(read(f"commits/{head}")["commit"]["tree"]["sha"] == tree,
            "The merged files differ from the PR.")
    comparison = read(f"compare/{before}...{head}?per_page=1")
    require(comparison["merge_base_commit"]["sha"] == before,
            "The tested PR did not include the previous tip.")

    runs = read(f"actions/runs?event=pull_request&head_sha={head}&per_page=100")
    checks = read(f"commits/{head}/check-runs?per_page=100")
    require(runs["total_count"] == len(runs["workflow_runs"]) and
            checks["total_count"] == len(checks["check_runs"]), "Incomplete check history.")
    # GitHub may empty a run's pull_requests after merge. The workflow
    # title retains the PR number and base at the time the run started.
    stamp = f"PR {pr['number']} on {before}"
    evidence = []
    for workflow, names in REQUIRED.items():
        matches = [r for r in runs["workflow_runs"]
                   if r["path"] == f".github/workflows/{workflow}.yaml" and
                   r["head_sha"] == head and r["event"] == "pull_request"]
        require(matches, f"Missing {workflow} run.")
        run = max(matches, key=lambda r: r["id"])
        require(run["display_title"] == stamp and run["head_branch"] == pr["head"]["ref"] and
                run["head_repository"]["full_name"] == pr["head"]["repo"]["full_name"] and
                pr["created_at"] <= run["created_at"] <= pr["merged_at"] and
                all(p["number"] == pr["number"] and p["base"]["sha"] == before
                    for p in run["pull_requests"]), f"Unrelated {workflow} run.")
        require(run["conclusion"] == "success", f"Unsuccessful {workflow} run.")
        for name in names:
            jobs = [c for c in checks["check_runs"] if c["name"] == name]
            require(len(jobs) == 1, f"Missing or ambiguous check for {name}.")
            job = jobs[0]
            require(job["app"]["slug"] == "github-actions" and
                    job["check_suite"]["id"] == run["check_suite_id"] and
                    job["head_sha"] == head and job["conclusion"] == "success" and
                    job["completed_at"] and job["completed_at"] <= pr["merged_at"],
                    f"Missing successful pre-merge evidence for {name}.")
        evidence.append(f"- [{workflow}]({run['html_url']})")
    return (f"Verified PR #{pr['number']} at `{head}` against `{before}`. "
            f"All {sum(map(len, REQUIRED.values()))} checks passed for tree `{tree}`.\n\n"
            + "\n".join(evidence))


if __name__ == "__main__":
    try:
        report = verify(os.environ["GITHUB_SHA"], os.environ["BEFORE"], os.environ["GITHUB_REF_NAME"])
        reuse = True
    except (KeyError, IndexError, TypeError, ValueError, OSError, subprocess.SubprocessError) as exc:
        reason = str(exc) if type(exc) is ValueError else type(exc).__name__
        report = f"Running the full suite on the pushed commit. {reason}"
        reuse = False
    print(report)
    with Path(os.environ["GITHUB_STEP_SUMMARY"]).open("a") as summary:
        print(report, file=summary)
    with Path(os.environ["GITHUB_OUTPUT"]).open("a") as output:
        print(f"reuse={str(reuse).lower()}", file=output)
