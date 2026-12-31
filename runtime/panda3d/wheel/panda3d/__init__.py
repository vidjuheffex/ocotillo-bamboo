"""Panda3D for Pyodide: every extension module lives in one side module."""

import importlib
import importlib.machinery
import importlib.util
import os
import sys

_LIBRARY = os.path.join(
    os.path.dirname(__file__), "_static.cpython-314-wasm32-emscripten.so"
)
_MODULES = ("panda3d.core", "panda3d.direct", "panda3d._p3dweb")


class _StaticFinder:
    @staticmethod
    def find_spec(name, path=None, target=None):
        if name in _MODULES:
            loader = importlib.machinery.ExtensionFileLoader(name, _LIBRARY)
            return importlib.util.spec_from_file_location(name, _LIBRARY, loader=loader)
        return None


sys.meta_path.insert(0, _StaticFinder)

importlib.import_module("panda3d.core")
# Registers the WebGL display and the image types, once panda3d.core is loaded.
importlib.import_module("panda3d._p3dweb")
