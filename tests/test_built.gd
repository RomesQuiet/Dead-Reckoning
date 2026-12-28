extends "res://tests/test_base.gd"
## The compiled C# is as new as its source (2026-12-28: the game folder ran an old build with new shaders, and the sea lay on a hill).


func run() -> void:
	for pair: Array in [["res://csharp/Sim", "Sim.dll"], ["res://src/bridge", "GameSim.dll"]]:
		var newest := 0
		for f in DirAccess.get_files_at(pair[0]):
			if f.ends_with(".cs"):
				newest = maxi(newest, FileAccess.get_modified_time(pair[0] + "/" + f))
		var built := FileAccess.get_modified_time("res://.godot/mono/temp/bin/Debug/" + pair[1])
		check(newest > 0 and built >= newest, "%s is as new as its source (if not: dotnet build GameSim.csproj)" % pair[1])
