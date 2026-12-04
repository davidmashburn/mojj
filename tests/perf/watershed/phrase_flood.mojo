from byte_frontier import ByteFrontier
from mojj import Expr, Noun


def watershed(surface: List[UInt8], seeds: List[Int], width: Int) raises -> List[Int]:
    return seeded_flood["identity", "identity"](surface, seeds, width)


def distance(surface: List[UInt8], seeds: List[Int], width: Int) raises -> List[Int]:
    return seeded_flood["0 bind times", "increment"](surface, seeds, width)


def high_first(surface: List[UInt8], seeds: List[Int], width: Int) raises -> List[Int]:
    return seeded_flood["255 bind minus", "identity"](surface, seeds, width)


def enqueue[priority: StringLiteral](
    mut queue: ByteFrontier, site: Int, height: UInt8
) raises:
    var level = Expr[priority].monad(Noun(Int(height))).as_int()
    if level < 0 or level > 255:
        raise Error("priority must be an integer from 0 to 255")
    queue.push(site, UInt8(level))


def seeded_flood[priority: StringLiteral, child_label: StringLiteral](
    surface: List[UInt8], seeds: List[Int], width: Int
) raises -> List[Int]:
    # The shared CLI validates a nonempty rectangular image and its markers.
    var labels = seeds.copy()
    var queue = ByteFrontier(len(labels))
    for site in range(len(labels)):
        if labels[site] != 0:
            enqueue[priority](queue, site, surface[site])
    while queue.has_items():
        var site = queue.pop()
        var col = site % width
        for direction in range(4):
            var near = site
            if direction == 0 and site >= width:
                near -= width
            elif direction == 1 and col > 0:
                near -= 1
            elif direction == 2 and col + 1 < width:
                near += 1
            elif direction == 3 and site < len(labels) - width:
                near += width
            else:
                continue
            if labels[near] == 0:
                var label = Expr[child_label].monad(Noun(labels[site])).as_int()
                if label <= 0:
                    raise Error("child label must be a positive integer")
                labels[near] = label
                enqueue[priority](queue, near, surface[near])
    return labels^
