"""Mahotas-style seeded watershed on uint8 heights with 4-neighbour flooding."""

from std.collections import List

@fieldwise_init
struct QueueEntry(ImplicitlyCopyable, Movable):
    var cost: UInt8
    var order: Int
    var pos: Int

    def before(self, other: QueueEntry) -> Bool:
        if self.cost != other.cost:
            return self.cost < other.cost
        return self.order < other.order


def heap_push(mut heap: List[QueueEntry], entry: QueueEntry):
    heap.append(entry)
    var i = len(heap) - 1
    while i > 0:
        var parent = (i - 1) // 2
        if heap[i].before(heap[parent]):
            var tmp = heap[i]
            heap[i] = heap[parent]
            heap[parent] = tmp
            i = parent
        else:
            break


def heap_pop(mut heap: List[QueueEntry]) -> QueueEntry:
    var root = heap[0]
    if len(heap) == 1:
        _ = heap.pop()
        return root
    var last = heap.pop()
    heap[0] = last
    var i = 0
    while True:
        var left = 2 * i + 1
        var right = left + 1
        var best = i
        if left < len(heap) and heap[left].before(heap[best]):
            best = left
        if right < len(heap) and heap[right].before(heap[best]):
            best = right
        if best == i:
            break
        var tmp = heap[i]
        heap[i] = heap[best]
        heap[best] = tmp
        i = best
    return root


def flood(heights: List[UInt8], seeds: List[Int], width: Int) -> List[Int]:
    var labels = seeds.copy()
    var heap = List[QueueEntry]()
    var order = 0
    for pos in range(len(seeds)):
        if seeds[pos] != 0:
            heap_push(heap, QueueEntry(heights[pos], order, pos))
            order += 1
    while len(heap) > 0:
        var site = heap_pop(heap).pos
        var col = site % width
        for direction in range(4):
            var neighbor = site
            if direction == 0 and site >= width:
                neighbor -= width
            elif direction == 1 and col > 0:
                neighbor -= 1
            elif direction == 2 and col + 1 < width:
                neighbor += 1
            elif direction == 3 and site + width < len(seeds):
                neighbor += width
            else:
                continue
            if labels[neighbor] == 0:
                labels[neighbor] = labels[site]
                heap_push(heap, QueueEntry(heights[neighbor], order, neighbor))
                order += 1
    return labels^
