"""Work around two upstream bugs when cross-building SageAttention (d1a57a5)
for sm_89 + sm_90a via Map2SLAM's build_sage_attention.sh:

1. Map2SLAM's scripts/install/sage_current_stream.patch stripped a trailing
   space on `query.data_ptr<int8_t>(), ` present in SageAttention @ d1a57a5.
2. SageAttention's setup.py passes the shared NVCC_FLAGS (containing both
   compute_89 and compute_90a) to `_qattn_sm90`, whose Hopper wgmma.* PTX
   instructions fail to assemble on sm_89. Strip compute_89/sm_89 only for
   `_qattn_sm90` so sm_89 + sm_90a both compile cleanly into one wheel.
"""
from pathlib import Path
import sys


def patch_current_stream_diff(patch_path: Path) -> None:
    text = patch_path.read_text(encoding="utf-8")
    old = "query.data_ptr<int8_t>(),\n"
    new = "query.data_ptr<int8_t>(), \n"
    if new in text:
        print(f"[patch_sage] {patch_path}: trailing space already present")
        return
    if old not in text:
        sys.exit(f"[patch_sage] ERROR: expected line not found in {patch_path}")
    patch_path.write_text(text.replace(old, new, 1), encoding="utf-8")
    print(f"[patch_sage] {patch_path}: restored trailing space for git apply")


def patch_setup_py(setup_path: Path) -> None:
    text = setup_path.read_text(encoding="utf-8")
    needle = (
        '                name="sageattention._qattn_sm90",\n'
        "                sources=[\n"
        '                    "csrc/qattn/pybind_sm90.cpp",\n'
        '                    "csrc/qattn/qk_int_sv_f8_cuda_sm90.cu",\n'
        "                ],\n"
        '                extra_compile_args={"cxx": CXX_FLAGS, "nvcc": NVCC_FLAGS},\n'
    )
    marker = "SM90_NVCC_FLAGS = ["
    if marker in text:
        print(f"[patch_sage] {setup_path}: _qattn_sm90 flag filter already applied")
        return
    if text.count(needle) != 1:
        sys.exit(
            f"[patch_sage] ERROR: expected _qattn_sm90 block count=1, got {text.count(needle)}"
        )
    replacement = (
        '                name="sageattention._qattn_sm90",\n'
        "                sources=[\n"
        '                    "csrc/qattn/pybind_sm90.cpp",\n'
        '                    "csrc/qattn/qk_int_sv_f8_cuda_sm90.cu",\n'
        "                ],\n"
        '                extra_compile_args={"cxx": CXX_FLAGS, "nvcc": SM90_NVCC_FLAGS},\n'
    )
    filter_def = (
        "    SM90_NVCC_FLAGS = [\n"
        "        f for i, f in enumerate(NVCC_FLAGS)\n"
        '        if not (f == "-gencode" and i + 1 < len(NVCC_FLAGS) and "compute_89" in NVCC_FLAGS[i + 1])\n'
        '        and not (i > 0 and NVCC_FLAGS[i - 1] == "-gencode" and "compute_89" in f)\n'
        "    ]\n"
        '    print("SM90_NVCC_FLAGS:", SM90_NVCC_FLAGS, flush=True)\n'
        "    if HAS_SM90:\n"
    )
    if text.count("    if HAS_SM90:\n") != 1:
        sys.exit("[patch_sage] ERROR: expected single `if HAS_SM90:` block")
    text = text.replace("    if HAS_SM90:\n", filter_def, 1)
    text = text.replace(needle, replacement, 1)
    setup_path.write_text(text, encoding="utf-8")
    print(f"[patch_sage] {setup_path}: filtered compute_89 out of _qattn_sm90 NVCC_FLAGS")


if __name__ == "__main__":
    patch_current_stream_diff(Path("scripts/install/sage_current_stream.patch"))
    patch_setup_py(Path("build/SageAttention/setup.py"))
