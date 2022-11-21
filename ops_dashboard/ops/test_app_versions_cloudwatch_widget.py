from ops.app_versions import build_table


def test_build_table():
    assert build_table(
        {
            ("account1", "main"): {
                "some_app": "1.2.3",
            },
            ("account2", "main"): {
                "some_app": "4.5.6",
            },
        }
    ) == [
        ["environment", "account1 / main", "account2 / main"],
        ["some_app", "1.2.3", "4.5.6"],
    ]
