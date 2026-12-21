"""Package the standalone interpreter, MLX and dependency licenses into one resource."""
import sys
import tarfile
from pathlib import Path

runtime, deps, output = map(Path, sys.argv[1:])
with tarfile.open(output, "w:gz", compresslevel=4) as archive:
    def include(entry):
        parts = Path(entry.name).parts
        if "__pycache__" in parts or parts[:2] == ("deps", "bin"):
            return None
        if entry.issym() and entry.linkname.startswith("/"):
            raise ValueError(entry.name)
        entry.uid = entry.gid = 0
        entry.uname = entry.gname = ""
        return entry

    archive.add(runtime, arcname="python", filter=include)
    archive.add(deps, arcname="deps", filter=include)
