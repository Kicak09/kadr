"""Makes the models of this folder from what their authors have published. Only needed for a new version of them.

make.py <folder with the originals> <this folder>, needs onnx, onnxruntime and numpy.
Originals: selfie_multiclass_256x256.tflite and blaze_face_short_range.tflite (MediaPipe, both turned into ONNX with
`python -m tf2onnx.convert --opset 17 --tflite <file> --output <file>`), yolox_nano.onnx (Megvii), u2netp.onnx (U-2-Net, from rembg).
"""
import sys

import numpy as np
import onnx
from onnx import TensorProto, helper, numpy_helper

source, target = sys.argv[1:3]


def halve(graph):
    """Stores the weights as 16-bit numbers; the runtime widens them once while loading."""
    casts = []
    for tensor in list(graph.initializer):
        values = numpy_helper.to_array(tensor)
        if values.dtype != np.float32 or values.size <= 64 or np.abs(values).max() > 6e4:
            continue
        graph.initializer.remove(tensor)
        graph.initializer.append(numpy_helper.from_array(values.astype(np.float16), tensor.name + "_half"))
        casts.append(helper.make_node("Cast", [tensor.name + "_half"], [tensor.name], to=TensorProto.FLOAT))
    for node in reversed(casts):
        graph.node.insert(0, node)


def save(model, name, half=True):
    if half:
        halve(model.graph)
    onnx.checker.check_model(model)
    onnx.save(model, f"{target}/{name}.onnx")


# Six classes come out: background, hair, body, face, clothes, other things. A person is everything but the background.
model = onnx.load(f"{source}/multi.onnx")
graph = model.graph
raw = graph.output[0].name
graph.initializer.extend([numpy_helper.from_array(np.array([0]), "k_from"), numpy_helper.from_array(np.array([1]), "k_to"),
                          numpy_helper.from_array(np.array([3]), "k_axis"), numpy_helper.from_array(np.float32(1), "k_one")])
graph.node.extend([helper.make_node("Softmax", [raw], ["k_soft"], axis=3), helper.make_node("Slice", ["k_soft", "k_from", "k_to", "k_axis"], ["k_back"]),
                   helper.make_node("Sub", ["k_one", "k_back"], ["person"])])
del graph.output[:]
graph.output.append(helper.make_tensor_value_info("person", TensorProto.FLOAT, [1, 256, 256, 1]))
save(model, "person")

# The network has seven outputs; the first one is the finished one.
model = onnx.load(f"{source}/u2netp.onnx")
del model.graph.output[1:]
save(model, "object")

save(onnx.load(f"{source}/face.onnx"), "face")
save(onnx.load(f"{source}/yolox_nano.onnx"), "people")
