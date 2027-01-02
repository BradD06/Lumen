"""Модель вырезания предмета (U²-Net-P, Apache 2.0) из ONNX в формат lib/shelves/cutout_net.dart.

Запуск: pip install onnx numpy
        python3 tool/cutout/convert.py u2netp.onnx assets/models/cutout.bin
Исходный файл: https://github.com/danielgatis/rembg/releases/tag/v0.0.0 (u2netp.onnx).

Файл: 4 байта — длина описания, описание в JSON (шаги сети по порядку), затем веса float16.
"""
import json
import struct
import sys

import numpy as np
import onnx
from onnx import numpy_helper

graph = onnx.load(sys.argv[1]).graph
weights = {i.name: numpy_helper.to_array(i) for i in graph.initializer}
maker = {o: n for n in graph.node for o in n.output}


def attrs(node):
    return {a.name: onnx.helper.get_attribute_value(a) for a in node.attribute}


def size_source(name):
    """Слой, чей размер берёт Resize: идём от размеров к узлу Shape."""
    found = []

    def walk(n, depth=0):
        node = maker.get(n)
        if node is None or depth > 8:
            return
        if node.op_type == 'Shape':
            found.append(node.input[0])
            return
        for i in node.input:
            walk(i, depth + 1)

    node = maker[name]  # Concat([N, C], [H, W])
    walk(node.input[1])
    assert len(set(found)) == 1, (name, found)
    return found[0]


steps, blob, ids, at = [], [], {graph.input[0].name: 0}, 0


def put(name):
    ids[name] = len(ids)
    return ids[name]


out = maker[graph.output[0].name]
assert out.op_type == 'Sigmoid'
# Нужен только первый, самый точный выход: берём то, от чего он зависит.
need, queue = set(), [out.input[0]]
while queue:
    n = queue.pop()
    if n in need or n not in maker:
        continue
    need.add(n)
    node = maker[n]
    queue += [size_source(node.input[3])] if node.op_type == 'Resize' else []
    queue += [node.input[0]] if node.op_type == 'Resize' else list(node.input)

relu = {n.input[0]: n.output[0] for n in graph.node if n.op_type == 'Relu'}
for n in graph.node:
    if not n.output or n.output[0] not in need:
        continue
    a = attrs(n)
    if n.op_type == 'Conv':
        w, b = weights[n.input[1]], weights[n.input[2]]
        k, d = w.shape[2], a['dilations'][0]
        assert a['strides'] == [1, 1] and a['pads'] == [d * (k // 2)] * 4 and a['group'] == 1
        act = relu.get(n.output[0])
        steps.append(
            {'op': 'conv', 'in': ids[n.input[0]], 'out': put(act or n.output[0]), 'cin': w.shape[1],
             'cout': w.shape[0], 'k': k, 'd': d, 'relu': act is not None, 'at': at})
        for part in (w, b):
            blob.append(part.astype('<f2').tobytes())
            at += part.size
    elif n.op_type == 'Relu':
        assert n.output[0] in ids
    elif n.op_type == 'MaxPool':
        assert a['kernel_shape'] == [2, 2] and a['strides'] == [2, 2] and a['ceil_mode'] == 1
        steps.append({'op': 'pool', 'in': ids[n.input[0]], 'out': put(n.output[0])})
    elif n.op_type == 'Resize':
        assert a['mode'] == b'linear' and a['coordinate_transformation_mode'] == b'pytorch_half_pixel'
        steps.append({'op': 'resize', 'in': ids[n.input[0]], 'like': ids[size_source(n.input[3])],
                      'out': put(n.output[0])})
    elif n.op_type == 'Concat':
        steps.append({'op': 'concat', 'ins': [ids[i] for i in n.input], 'out': put(n.output[0])})
    elif n.op_type == 'Add':
        steps.append({'op': 'add', 'ins': [ids[i] for i in n.input], 'out': put(n.output[0])})
    elif n.op_type not in ('Constant', 'Shape', 'Gather', 'Unsqueeze', 'Slice', 'Cast'):
        raise SystemExit(f'Неизвестный шаг {n.op_type}')

# После какого шага слой больше не нужен: память освобождается сразу.
last = {}
for i, s in enumerate(steps):
    for x in [s.get('in'), s.get('like'), *s.get('ins', [])]:
        if x is not None:
            last[x] = i
for x, i in last.items():
    steps[i].setdefault('free', []).append(x)

head = json.dumps({'steps': steps, 'out': ids[out.input[0]]}, separators=(',', ':')).encode()
head += b' ' * (-(len(head) + 4) % 4)
with open(sys.argv[2], 'wb') as f:
    f.write(struct.pack('<I', len(head)) + head + b''.join(blob))
print(len(steps), 'steps', at, 'weights')
