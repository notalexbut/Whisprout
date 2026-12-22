# Third-party software

The MIT license covers Whisprout’s original code. The runtime includes CPython 3.12.12 (python-build-standalone via uv) and the macOS arm64 packages listed in [requirements.txt](requirements.txt), including MLX, MLX Audio and MLX VLM. These components retain their own licenses. The packaged runtime keeps upstream notices, including the Python license and package metadata.

In the signed Mac download, look under `Whisprout.app/Contents/Resources/Runtime/`. Local builds extract these files to `~/Library/Application Support/Whisprout/Runtime-1/` on first launch.

- `python/lib/python3.12/LICENSE.txt`
- `deps/*.dist-info/licenses/`, individual LICENSE files and METADATA
- License and notice files shipped with native libraries inside package directories

Whisprout does not bundle model weights. On setup, it verifies local copies or downloads the chosen MLX conversions from [mlx-community](https://huggingface.co/mlx-community). See [the catalog](Source/models.json) for exact revisions and their model cards for terms. Model families include [Qwen3-ASR](https://huggingface.co/Qwen/Qwen3-ASR-1.7B) and [Qwen3.5](https://huggingface.co/Qwen/Qwen3.5-2B).
