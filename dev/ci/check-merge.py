"""Offline checks for merge evidence. No GitHub token or network required."""
import runpy
import unittest
from pathlib import Path

proof = runpy.run_path(str(Path(__file__).with_name("verify-merge.py")))


class MergeEvidence(unittest.TestCase):
    def setUp(self):
        self.pr = dict(number=10, merged_at="2026-01-02T00:00:00Z", merge_commit_sha="merge",
                       created_at="2025-12-01T00:00:00Z", base=dict(ref="main", sha="base"),
                       head=dict(sha="head", ref="topic", repo=dict(full_name="a/b")))
        self.runs = []
        self.jobs = []
        for index, (workflow, names) in enumerate(proof["REQUIRED"].items()):
            self.runs.append(dict(id=index, check_suite_id=index, event="pull_request",
                                  display_title="PR 10 on base", head_branch="topic", pull_requests=[],
                                  head_repository=dict(full_name="a/b"), created_at="2025-12-25T00:00:00Z",
                                  head_sha="head", path=f".github/workflows/{workflow}.yaml",
                                  conclusion="success", html_url="https://example.org/run"))
            for name in names:
                self.jobs.append(dict(name=name, check_suite=dict(id=index), head_sha="head",
                                      app=dict(slug="github-actions"), conclusion="success",
                                      completed_at="2026-01-01T00:00:00Z"))
        self.data = {
            "commits/merge": dict(sha="merge", parents=[dict(sha="base")],
                                  commit=dict(tree=dict(sha="tree"))),
            "commits/merge/pulls": [self.pr],
            "commits/head": dict(commit=dict(tree=dict(sha="tree"))),
            "compare/base...head?per_page=1": dict(merge_base_commit=dict(sha="base")),
            "actions/runs?event=pull_request&head_sha=head&per_page=100":
                dict(total_count=len(self.runs), workflow_runs=self.runs),
            "commits/head/check-runs?per_page=100": dict(total_count=21, check_runs=self.jobs),
        }

    def verify(self):
        return proof["verify"]("merge", "base", "main", self.data.__getitem__)

    def test_exact(self):
        self.assertIn("All 21 checks passed", self.verify())

    def test_stamps(self):
        for name in proof["REQUIRED"]:
            workflow = Path(".github/workflows") / f"{name}.yaml"
            self.assertIn("""run-name: ${{ github.event_name == 'pull_request' && format('PR {0} on {1}', github.event.pull_request.number, github.event.pull_request.base.sha) || github.workflow }}""", workflow.read_text().splitlines())

    def test_wrong_push(self):
        with self.assertRaises(ValueError):
            proof["verify"]("merge", "stale", "main", self.data.__getitem__)
        self.data["commits/merge/pulls"] = []
        with self.assertRaises(ValueError):
            self.verify()

    def test_changed_tree(self):
        self.data["commits/head"]["commit"]["tree"]["sha"] = "changed"
        with self.assertRaises(ValueError):
            self.verify()

    def test_behind(self):
        self.data["compare/base...head?per_page=1"]["merge_base_commit"]["sha"] = "older"
        with self.assertRaises(ValueError):
            self.verify()

    def test_incomplete(self):
        self.jobs.pop()
        with self.assertRaises(ValueError):
            self.verify()
        self.data["commits/head/check-runs?per_page=100"]["total_count"] -= 1
        with self.assertRaises(ValueError):
            self.verify()

    def test_unproven_jobs(self):
        for job in self.jobs:
            for field, value in (("conclusion", "failure"), ("conclusion", "skipped"),
                                 ("conclusion", "cancelled"), ("conclusion", None),
                                 ("app", dict(slug="different")), ("check_suite", dict(id=-1)),
                                 ("completed_at", "2026-01-03T00:00:00Z"), ("head_sha", "older")):
                with self.subTest(name=job["name"], field=field, value=value):
                    saved = job[field]
                    job[field] = value
                    with self.assertRaises(ValueError):
                        self.verify()
                    job[field] = saved

    def test_wrong_run(self):
        for key, value in (("path", "other.yaml"), ("event", "push"),
                           ("display_title", "PR 11 on base"), ("display_title", "PR 10 on stale"),
                           ("head_branch", "elsewhere"), ("head_repository", dict(full_name="x/y")),
                           ("pull_requests", [dict(number=11)]), ("created_at", "2025-10-01T00:00:00Z"),
                           ("conclusion", "failure"), ("head_sha", "older")):
            saved = self.runs[0][key]
            self.runs[0][key] = value
            with self.assertRaises(ValueError):
                self.verify()
            self.runs[0][key] = saved


if __name__ == "__main__":
    unittest.main()
