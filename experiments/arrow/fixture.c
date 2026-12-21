// Arrow C Data Interface ABI. See https://arrow.apache.org/docs/format/CDataInterface.html
#ifdef NDEBUG
#error "The fixture requires active assertions"
#endif
#include <assert.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct ArrowSchema {
    const char *format, *name, *metadata;
    int64_t flags, n_children;
    struct ArrowSchema **children, *dictionary;
    void (*release)(struct ArrowSchema *);
    void *private_data;
};

struct ArrowArray {
    int64_t length, null_count, offset, n_buffers, n_children;
    const void **buffers;
    struct ArrowArray **children, *dictionary;
    void (*release)(struct ArrowArray *);
    void *private_data;
};

_Static_assert(sizeof(double) == 8 && sizeof(intptr_t) == 8, "requires 64-bit ABI");
extern int32_t mojj_read(const double *, intptr_t, uintptr_t, double *);
extern int32_t moxi_read(const double *, intptr_t, uintptr_t, double *);

static const double seed[] = {-4, -1, 0, 2, 5};
enum { COUNT = sizeof seed / sizeof *seed };

struct Producer {
    struct ArrowSchema schema;
    struct ArrowArray array;
    const void *buffers[2];
    double *storage;
    size_t capacity_bytes;
    int schema_releases, array_releases, allocations;
};

static void release_schema(struct ArrowSchema *schema) {
    struct Producer *p = schema->private_data;
    assert(schema->release && !p->schema_releases);
    ++p->schema_releases;
    schema->release = NULL;
}

static void release_array(struct ArrowArray *array) {
    struct Producer *p = array->private_data;
    assert(array->release && !p->array_releases);
    ++p->array_releases;
    free(p->storage);
    p->storage = NULL;
    array->release = NULL;
}

static double *allocate_values(struct Producer *p, size_t bytes) {
    double *data = malloc(bytes);
    if (data) ++p->allocations;
    return data;
}

static void produce(struct Producer *p) {
    *p = (struct Producer){.capacity_bytes = sizeof seed};
    p->storage = allocate_values(p, sizeof seed);
    assert(p->storage);
    memcpy(p->storage, seed, sizeof seed);
    p->buffers[1] = p->storage;
    p->schema = (struct ArrowSchema){
        .format = "g", .release = release_schema, .private_data = p,
    };
    p->array = (struct ArrowArray){
        .length = COUNT, .n_buffers = 2, .buffers = p->buffers,
        .release = release_array, .private_data = p,
    };
}

static void release(struct Producer *p) {
    if (p->array.release) p->array.release(&p->array);
    if (p->schema.release) p->schema.release(&p->schema);
}

// The trusted fixture also supplies the buffer extent. Arrow alone cannot
// establish that a foreign pointer names enough live storage for its length.
static int supported(const struct ArrowSchema *s, const struct ArrowArray *a,
                     const double *storage, size_t capacity_bytes) {
    return s->release && a->release && s->format && !strcmp(s->format, "g") &&
           !s->metadata && !s->dictionary && !a->dictionary &&
           !s->n_children && !a->n_children && a->length > 0 &&
           (uint64_t)a->length <= capacity_bytes / sizeof(double) &&
           a->offset == 0 && a->null_count == 0 && a->n_buffers == 2 &&
           a->buffers && !a->buffers[0] && a->buffers[1] &&
           (uintptr_t)a->buffers[1] % _Alignof(double) == 0 &&
           a->buffers[1] == storage;
}

enum Mode { BORROW, COPY };
enum Status { OK, UNSUPPORTED, OUT_OF_MEMORY, MOJJ_FAILED, MOXI_FAILED };
struct Results { double mean, pixels; };

static enum Status consume(struct Producer *p, enum Mode mode, struct Results *out) {
    enum Status status = UNSUPPORTED;
    double *copy = NULL;
    if (!supported(&p->schema, &p->array, p->storage, p->capacity_bytes)) goto done;
    const intptr_t n = p->array.length;
    const size_t bytes = (size_t)n * sizeof(double);
    const double *values = p->array.buffers[1];
    uintptr_t expected = (uintptr_t)p->storage;
    if (mode == COPY) {
        copy = allocate_values(p, bytes);
        if (!copy) {
            status = OUT_OF_MEMORY;
            goto done;
        }
        memcpy(copy, values, bytes);
        assert(copy != values);
        expected = (uintptr_t)copy;
        values = copy;
        release(p);  // Both readers must work after the original is gone.
    }

    assert(p->schema_releases == (mode == COPY) && p->array_releases == (mode == COPY));
    if (!mojj_read(values, n, expected, &out->mean)) {
        status = MOJJ_FAILED;
        goto done;
    }
    assert(p->schema_releases == (mode == COPY) && p->array_releases == (mode == COPY));
    status = moxi_read(values, n, expected, &out->pixels) ? OK : MOXI_FAILED;
    if (status == OK) assert(memcmp(values, seed, bytes) == 0);
done:
    free(copy);
    release(p);
    assert(!p->array.release && !p->schema.release);
    assert(p->array_releases == 1 && p->schema_releases == 1);
    return status;
}

int main(void) {
    struct Producer p;
    struct Results borrowed, owned;
    produce(&p);
    assert(consume(&p, BORROW, &borrowed) == OK);
    assert(p.allocations == 1 && borrowed.mean == 46.0 / 5 && borrowed.pixels == 1470);
    produce(&p);
    assert(consume(&p, COPY, &owned) == OK);
    assert(p.allocations == 2 && owned.mean == borrowed.mean && owned.pixels == borrowed.pixels);
    printf("mean=%g weighted_pixels=%g extra_value_allocations=0/1 (borrow/copy)\n",
           borrowed.mean, borrowed.pixels);

    // Every malformed descriptor owns its original allocation independently
    // of the corrupted public fields. No invalid pointer reaches a reader.
    int rejected = 0;
#define REJECT(change) do {                       \
        produce(&p);                              \
        change;                                   \
        assert(consume(&p, BORROW, &borrowed) == UNSUPPORTED); \
        assert(p.allocations == 1);               \
        ++rejected;                               \
    } while (0)
    REJECT(p.schema.format = "f");
    REJECT(p.schema.format = NULL);
    REJECT(p.schema.metadata = "extension");
    REJECT(p.schema.dictionary = &p.schema);
    REJECT(p.array.dictionary = &p.array);
    REJECT(p.schema.n_children = 1);
    REJECT(p.array.n_children = 1);
    REJECT(p.array.length = 0);
    REJECT(p.array.length = -1);
    REJECT(p.array.length = COUNT + 1);
    REJECT(p.array.length = INT64_MAX);
    REJECT(p.array.offset = -1);
    REJECT(p.array.offset = 1);
    REJECT(p.array.null_count = -1);
    REJECT(p.array.null_count = 1);
    REJECT(p.array.n_buffers = 1);
    REJECT(p.array.buffers = NULL);
    REJECT(p.buffers[0] = seed);
    REJECT(p.buffers[1] = NULL);
    REJECT(p.buffers[1] = seed);
    REJECT(p.buffers[1] = (const char *)p.storage + 1);
    REJECT(release_schema(&p.schema));
    REJECT(release_array(&p.array));
#undef REJECT

    produce(&p);
    p.storage[1] = NAN;
    assert(consume(&p, BORROW, &borrowed) == MOXI_FAILED);
    assert(isnan(borrowed.mean));
    printf("rejected=%d second_reader_failure=1 releases_per_handle=1\n", rejected);
    return 0;
}
