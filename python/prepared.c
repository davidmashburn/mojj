#define PY_SSIZE_T_CLEAN
#include <Python.h>
#include <stdint.h>
#include <string.h>

extern int32_t mojj_python_run_prepared(const unsigned char *, Py_ssize_t,
    const double *, Py_ssize_t, double *, Py_ssize_t, unsigned char *, Py_ssize_t);

static int can_borrow(const Py_buffer *view) {
    if (view->ndim != 1 || !view->shape || !view->format ||
        view->itemsize != sizeof(double) || view->len < 0 ||
        view->len % sizeof(double) || view->shape[0] != view->len / (Py_ssize_t)sizeof(double) ||
        (view->suboffsets && view->suboffsets[0] >= 0) ||
        (uintptr_t)view->buf % _Alignof(double) || !PyBuffer_IsContiguous(view, 'C'))
        return 0;
    const char *format = view->format;
    if (*format == '@' || *format == '=' || *format == (PY_BIG_ENDIAN ? '>' : '<'))
        ++format;
    return strcmp(format, "d") == 0;
}

static PyObject *reduce_value(PyObject *state, PyObject *args, PyObject *kwargs) {
    PyObject *value;
    if (kwargs == NULL && PyTuple_Size(args) == 1) {
        value = PyTuple_GetItem(args, 0);
    } else {
        static char *keywords[] = {"value", NULL};
        if (!PyArg_ParseTupleAndKeywords(args, kwargs, "O:reduce", keywords, &value))
            return NULL;
    }

    if (PyObject_CheckBuffer(value)) {
        Py_buffer view;
        if (PyObject_GetBuffer(value, &view, PyBUF_FULL_RO) < 0)
            return NULL;
        if (can_borrow(&view)) {
            PyObject *program = PyTuple_GetItem(state, 0);
            double answer;
            unsigned char diagnostic[1024];
            int32_t status = mojj_python_run_prepared(
                (const unsigned char *)PyBytes_AsString(program), PyBytes_Size(program),
                view.buf, view.shape[0], &answer, 1, diagnostic, sizeof(diagnostic));
            PyBuffer_Release(&view);
            if (status) {
                return PyObject_CallFunction(PyTuple_GetItem(state, 2), "iy",
                                             status, (const char *)diagnostic);
            }
            return PyFloat_FromDouble(answer);
        }
        PyBuffer_Release(&view);
    }
    return PyObject_CallFunctionObjArgs(PyTuple_GetItem(state, 1), value, NULL);
}

static PyMethodDef reduction = {
    "reduce", (PyCFunction)(void (*)(void))reduce_value, METH_VARARGS | METH_KEYWORDS,
    "Evaluate a prepared Mojj reduction on a rank-one Float64 input."
};

static PyObject *bind_program(PyObject *module, PyObject *args) {
    PyObject *program, *fallback, *check_status;
    if (!PyArg_ParseTuple(args, "SOO:bind", &program, &fallback, &check_status))
        return NULL;
    return PyCFunction_NewEx(&reduction, args, NULL);
}

static PyMethodDef methods[] = {
    {"bind", bind_program, METH_VARARGS, "Bind a validated program and its conversion fallback."},
    {NULL, NULL, 0, NULL}
};
static struct PyModuleDef module = {
    PyModuleDef_HEAD_INIT, "_prepared", NULL, -1, methods
};
PyMODINIT_FUNC PyInit__prepared(void) {
    return PyModule_Create(&module);
}
