"""產生鑑定用的魔法陣 Lottie 動畫（appraisal_circle.json）。"""
import json, sys

W = H = 400
FR, OP = 60, 180
GOLD = [0.95, 0.72, 0.29, 1]
LIGHT = [1.0, 0.88, 0.6, 1]


def static(v):
    return {"a": 0, "k": v}


def linear(frames):
    """frames: list of (t, value, hold)"""
    keys = []
    for t, v, *rest in frames:
        k = {"t": t, "s": v if isinstance(v, list) else [v],
             "i": {"x": [1], "y": [1]}, "o": {"x": [0], "y": [0]}}
        if rest and rest[0]:
            k["h"] = 1
        keys.append(k)
    return {"a": 1, "k": keys}


def transform(rotation=None, scale=None, opacity=None):
    return {
        "o": opacity or static(100),
        "r": rotation or static(0),
        "p": static([W / 2, H / 2, 0]),
        "a": static([0, 0, 0]),
        "s": scale or static([100, 100, 100]),
    }


def group(items):
    return {"ty": "gr", "it": items + [{
        "ty": "tr", "p": static([0, 0]), "a": static([0, 0]), "s": static([100, 100]),
        "r": static(0), "o": static(100), "sk": static(0), "sa": static(0)}]}


def ellipse(size, pos=(0, 0)):
    return {"ty": "el", "p": static(list(pos)), "s": static([size, size])}


def stroke(color, width, opacity=100, dash=None):
    s = {"ty": "st", "c": static(color), "o": static(opacity), "w": static(width), "lc": 2, "lj": 2, "ml": 4}
    if dash:
        s["d"] = [{"n": "d", "nm": "dash", "v": static(dash[0])},
                  {"n": "g", "nm": "gap", "v": static(dash[1])},
                  {"n": "o", "nm": "offset", "v": static(0)}]
    return s


def fill(color, opacity=100):
    return {"ty": "fl", "c": static(color), "o": static(opacity), "r": 1}


def polygon(points, radius, rotation=0):
    return {"ty": "sr", "sy": 2, "d": 1, "pt": static(points), "p": static([0, 0]),
            "r": static(rotation), "or": static(radius), "os": static(0)}


layers = []


def layer(name, shapes, ks):
    layers.append({"ddd": 0, "ind": len(layers) + 1, "ty": 4, "nm": name, "sr": 1, "ks": ks, "ao": 0,
                   "shapes": shapes, "ip": 0, "op": OP, "st": 0, "bm": 0})


spin = lambda deg: linear([(0, 0), (OP, deg)])

# 由上到下（Lottie 的第一個 layer 在最上面）
layer("orbit dots", [group([ellipse(10, (170, 0)), ellipse(10, (-170, 0)), ellipse(7, (0, 170)), ellipse(7, (0, -170)), fill(LIGHT)])],
      transform(rotation=spin(-240)))
layer("pulse", [group([ellipse(360), stroke(LIGHT, 2)])],
      transform(scale=linear([(0, [30, 30, 100]), (90, [112, 112, 100], True), (91, [30, 30, 100]), (OP, [112, 112, 100])]),
                opacity=linear([(0, 90), (90, 0, True), (91, 90), (OP, 0)])))
layer("hexagram", [group([polygon(3, 118, 0), polygon(3, 118, 180), stroke(GOLD, 2, 75)])],
      transform(rotation=spin(-120)))
layer("inner ring", [group([ellipse(150), stroke(GOLD, 1.5, 70, (3, 6))])],
      transform(rotation=spin(240)))
layer("ticks", [group([ellipse(300), stroke(GOLD, 10, 55, (1.5, 9))])],
      transform(rotation=spin(-180)))
layer("dashed ring", [group([ellipse(340), stroke(LIGHT, 2.5, 90, (18, 12))])],
      transform(rotation=spin(360)))
layer("outer ring", [group([ellipse(384), stroke(GOLD, 3, 95)])], transform())
layer("core glow", [group([ellipse(240), fill(GOLD, 10)])],
      transform(scale=linear([(0, [90, 90, 100]), (90, [105, 105, 100]), (OP, [90, 90, 100])])))

doc = {"v": "5.7.4", "fr": FR, "ip": 0, "op": OP, "w": W, "h": H, "nm": "appraisal_circle", "ddd": 0,
       "assets": [], "layers": layers}
with open(sys.argv[1], "w") as f:
    json.dump(doc, f, separators=(",", ":"))
print("wrote", sys.argv[1], len(layers), "layers")
