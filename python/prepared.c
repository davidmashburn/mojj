#define PY_SSIZE_T_CLEAN
#include <Python.h>
#include <stdint.h>
#include <string.h>

extern int32_t mojj_python_run_prepared(const unsigned char *, Py_ssize_t,
    const double *, Py_ssize_t, double *, Py_ssize_t, unsigned char *, Py_ssize_t);

extern int32_t mojj_python_prepared_is_vector(const unsigned char *, Py_ssize_t);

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

static PyObject *input_argument(PyObject *args, PyObject *kwargs) {
    if (kwargs == NULL && PyTuple_Size(args) == 1)
        return PyTuple_GetItem(args, 0);
    PyObject *value;
    static char *keywords[] = {"value", NULL};
    if (!PyArg_ParseTupleAndKeywords(args, kwargs, "O:prepared", keywords, &value))
        return NULL;
    return value;
}

static PyObject *reduce_value(PyObject *state, PyObject *args, PyObject *kwargs) {
    PyObject *value = input_argument(args, kwargs);
    if (value == NULL)
        return NULL;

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

/* A successful acquisition pins either the exporter or its aligned copy. */
static int vector_input(PyObject *value, PyObject *convert, Py_buffer *view) {
    if (PyObject_CheckBuffer(value)) {
        if (PyObject_GetBuffer(value, view, PyBUF_FULL_RO) < 0)
            return -1;
        if (can_borrow(view))
            return 0;
        PyBuffer_Release(view);
    }
    PyObject *storage = PyObject_CallFunctionObjArgs(convert, value, NULL);
    if (storage == NULL)
        return -1;
    int status = PyObject_GetBuffer(storage, view, PyBUF_FULL_RO);
    Py_DECREF(storage);
    if (status == 0 && !can_borrow(view)) {
        PyBuffer_Release(view);
        PyErr_SetString(PyExc_ValueError, "invalid converted Float64 vector");
        return -1;
    }
    return status;
}

static PyObject *map_value(PyObject *state, PyObject *args, PyObject *kwargs) {
    PyObject *value = input_argument(args, kwargs);
    Py_buffer input, output;
    if (value == NULL || vector_input(value, PyTuple_GetItem(state, 3), &input) < 0)
        return NULL;

    PyObject *allocation = PyObject_CallFunction(PyTuple_GetItem(state, 4), "On",
                                                 value, input.shape[0]);
    PyObject *answer = NULL;
    PyObject *buffer, *as_list;
    if (allocation == NULL || !PyArg_ParseTuple(allocation, "OO", &buffer, &as_list))
        goto done;
    if (PyObject_GetBuffer(buffer, &output, PyBUF_FULL) < 0)
        goto done;
    if (!can_borrow(&output) || output.shape[0] != input.shape[0]) {
        PyErr_SetString(PyExc_ValueError, "invalid prepared Float64 output buffer");
    } else {
        PyObject *program = PyTuple_GetItem(state, 0);
        unsigned char diagnostic[1024];
        int32_t status = mojj_python_run_prepared(
            (const unsigned char *)PyBytes_AsString(program), PyBytes_Size(program),
            input.buf, input.shape[0], output.buf, output.shape[0], diagnostic, sizeof(diagnostic));
        if (status)
            answer = PyObject_CallFunction(PyTuple_GetItem(state, 2), "iy",
                                           status, (const char *)diagnostic);
        else
            answer = as_list == Py_True ? PySequence_List(buffer) : Py_NewRef(buffer);
    }
    PyBuffer_Release(&output);
done:
    Py_XDECREF(allocation);
    PyBuffer_Release(&input);
    return answer;
}

static PyMethodDef mapping = {
    "map", (PyCFunction)(void (*)(void))map_value, METH_VARARGS | METH_KEYWORDS,
    "Evaluate a prepared vector-valued Mojj phrase."
};

static PyMethodDef reduction = {
    "reduce", (PyCFunction)(void (*)(void))reduce_value, METH_VARARGS | METH_KEYWORDS,
    "Evaluate a prepared Mojj reduction on a rank-one Float64 input."
};

static PyObject *bind_program(PyObject *module, PyObject *args) {
    PyObject *program, *fallback, *check_status, *convert, *allocate;
    if (!PyArg_ParseTuple(args, "SOOOO:bind", &program, &fallback, &check_status, &convert, &allocate))
        return NULL;
    int vector = mojj_python_prepared_is_vector((const unsigned char *)PyBytes_AsString(program),
                                                PyBytes_Size(program));
    return PyCFunction_NewEx(vector ? &mapping : &reduction, args, NULL);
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
