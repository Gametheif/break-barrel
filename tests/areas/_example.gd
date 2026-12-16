extends RefCounted
## Template for an area test file. Copy to tests/areas/<area>.gd (no leading "_": files starting with "_"
## are skipped). Run only it with:  tests/run.ps1 -GodotArgs '--headless','--path','.','--','--autotest','--area=<area>'
## The full autotest runs every area file too.
##   t  the autotest node: t.check(name, ok, info), await t.frames(n), t._clear(m), await t._snap(path, tag, act, n)
##   m  Main (m.spawn_cowboy(...))      p  the Player (reset at (11.5, 0, 66.5) on Main Street before each file)


func tests(t, m, p) -> void:
	await t.frames(2)
	t.check("example_area_ran", p != null)


func shots(t, m, p, path: String) -> void:
	await t._snap(path, "example", func(): pass, 5)