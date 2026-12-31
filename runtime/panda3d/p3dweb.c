/* Registers Panda3D's statically linked plug-ins once panda3d.core is loaded. */
#include <Python.h>

extern void init_libpnmimagetypes(void);
extern void init_libwebgldisplay(void);

static struct PyModuleDef p3dweb_module = {
  PyModuleDef_HEAD_INIT, "_p3dweb", NULL, -1, NULL,
};

PyMODINIT_FUNC PyInit__p3dweb(void) {
  init_libpnmimagetypes();
  init_libwebgldisplay();
  return PyModule_Create(&p3dweb_module);
}
