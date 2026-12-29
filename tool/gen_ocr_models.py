#!/usr/bin/env python3
"""Memperkecil model PaddleOCR untuk pembaca struk di Windows dan Linux.

Pemakaian: python3 tool/gen_ocr_models.py FOLDER_MODEL
FOLDER_MODEL berisi ch_PP-OCRv3_det_infer.onnx dan ch_PP-OCRv4_rec_infer.onnx
(paket npm paddle-ocr-onnx-models 0.2.0, lisensi model Apache-2.0).
Butuh: pip install onnx onnxconverter-common numpy

- Pengenal huruf: 6.625 aksara dipangkas menjadi huruf Latin, angka, dan tanda
  baca. Hasilnya lebih kecil dan tidak pernah keliru menulis aksara lain.
- Bobot disimpan sebagai float16 lalu dibuka lagi menjadi float32 saat dimuat.
"""
import sys
from pathlib import Path

import numpy as np
import onnx
from onnx import TensorProto, helper, numpy_helper

OUT = Path(__file__).resolve().parent.parent / "native" / "ocr" / "models"
KEEP = "".join(chr(c) for c in range(33, 127)) + "×é "


def half(m):
    """Bobot besar menjadi float16 + Cast ke float32."""
    casts = []
    for t in list(m.graph.initializer):
        a = numpy_helper.to_array(t)
        if t.data_type != TensorProto.FLOAT or a.size < 64:
            continue
        name = t.name
        m.graph.initializer.remove(t)
        small = np.clip(a, -65504, 65504).astype(np.float16)
        m.graph.initializer.append(numpy_helper.from_array(small, name + "_h"))
        casts.append(helper.make_node("Cast", [name + "_h"], [name], to=TensorProto.FLOAT))
    for c in reversed(casts):
        m.graph.node.insert(0, c)
    return m


def lift(m):
    """Constant menjadi initializer supaya ikut diperkecil."""
    for n in list(m.graph.node):
        if n.op_type == "Constant" and n.attribute[0].name == "value":
            t = onnx.TensorProto()
            t.CopyFrom(n.attribute[0].t)
            t.name = n.output[0]
            m.graph.initializer.append(t)
            m.graph.node.remove(n)
    return m


def latin(m):
    chars = next(p.value for p in m.metadata_props if p.key == "character").splitlines()
    # Keluaran model: 0 = kosong, lalu isi kamus, lalu spasi.
    index = {c: i + 1 for i, c in reversed(list(enumerate(chars)))}
    index[" "] = len(chars) + 1
    keep = [c for c in KEEP if c in index]
    cols = [0] + [index[c] for c in keep]
    soft = m.graph.node[-1]
    assert soft.op_type == "Softmax"
    add = next(n for n in m.graph.node if soft.input[0] in n.output)
    mul = next(n for n in m.graph.node if add.input[0] in n.output)
    for n in (add, mul):
        t = next(t for t in m.graph.initializer if t.name == n.input[1])
        a = numpy_helper.to_array(t)[..., cols]
        t.CopyFrom(numpy_helper.from_array(a, t.name))
    m.graph.output[0].type.tensor_type.shape.dim[2].dim_value = len(cols)
    del m.metadata_props[:]
    return m, keep


src = Path(sys.argv[1])
OUT.mkdir(parents=True, exist_ok=True)
det = half(lift(onnx.load(src / "ch_PP-OCRv3_det_infer.onnx")))
rec, chars = latin(lift(onnx.load(src / "ch_PP-OCRv4_rec_infer.onnx")))
rec = half(rec)
for name, m in (("det", det), ("rec", rec)):
    onnx.checker.check_model(m)
    onnx.save(m, OUT / f"{name}.onnx")
    print(name, (OUT / f"{name}.onnx").stat().st_size)
(OUT / "huruf.txt").write_text("".join(chars), encoding="utf-8")
print(len(chars), "huruf")
