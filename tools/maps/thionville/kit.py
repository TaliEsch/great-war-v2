"""Only the inspected pair of private editor exports may enter the first ground trial."""

from pathlib import Path

from tools.twwf import package
from tools.twwf.validation import require

from . import probe, readback

PINS = {
    "V2_THIONVILLE.ted": "e9a4bb9812486e603f622c109d5df1fdd2bf9a26059846e8a041fb4c7038af4c",
    "V2_THIONVILLE_RIDGE_CTRL.sob": "5b63b89370e03e8a17bcc0528f27eaa1d6b5e0770e38581a759c87b56b123622",
    "V2_THIONVILLE_RIDGE_CTRL.cpd": "118608dd8ad076e91ca0453bd4609e963714cecc052fbf0d8193e872196f6c91",
    "V2_THIONVILLE_RIDGE_CTRL.gpd": "d0819072b95d121dbad8a83aa5797b3172d1a8fec0ae70bcc6bf0519df58cb18",
    "V2_THIONVILLE_RIDGE_SHARED.sob": "35ae9375d69261d7a353bd9ccdfe9288cb5aaddf89fa91a092a60d9333e7ac18",
    "V2_THIONVILLE_RIDGE_SHARED.cpd": "aa787e7f8afc618f34e6a5a1f6fd19179b967caa0e0d493b27d7264cf4ddf01c",
    "V2_THIONVILLE_RIDGE_SHARED.gpd": "858a58200603e78925711c9f5155f8731a4a6bcc23284d8631974ff6158b49ab",
    "V2_THIONVILLE_VALE_CTRL.sob": "d71c1e3d4d87e9e2256f8fe9358b8eda53249a09fc6b1d09cd88ec6e9e619b31",
    "V2_THIONVILLE_VALE_CTRL.cpd": "118608dd8ad076e91ca0453bd4609e963714cecc052fbf0d8193e872196f6c91",
    "V2_THIONVILLE_VALE_CTRL.gpd": "bbc025cb779f373687f43f0ff767f7ec213a7b2d07704da3347e59431826b1c0",
    "V2_THIONVILLE_VALE_SHARED.sob": "595be5b84d2dfcacac55ab8177052ed4b5e4c7904db84792a110bfa75f32c5d7",
    "V2_THIONVILLE_VALE_SHARED.cpd": "db88b15062d91264a7e78671d3c9e3fd218cae6e093157eb5417b5b15bffde92",
    "V2_THIONVILLE_VALE_SHARED.gpd": "efb803c82416d9b084a5731ba83ef91516939f473561bcc50adfcac50934ea10",
}
FOLDERS = {".ted": "", ".cpd": "Passability/", ".gpd": "Passability/", ".sob": "ServerObjects/"}


def art():
    """Read and authenticate the corrected payloads before assigning game paths."""
    layers = readback.assets()
    require({key: package.digest(body) for key, body in layers.items()} == PINS, "unreviewed ground layers")
    return {"Data/Art/Maps/" + FOLDERS[Path(name).suffix] + name: body for name, body in layers.items()}


def files(rev, src):
    """Combine the fixed controls and map, keeping the art tree exclusive to this pair."""
    data = probe.controls(rev, src)
    require(not any(key.casefold().startswith("data/art/") for key in data), "unexpected bundled art")
    data.update(art())
    return data
