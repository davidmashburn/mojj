enum Direction:
    case left
    case right


def step(direction: Direction) -> Int:
    match direction:
        case .left:
            return -1
        case .right:
            return 1


def main():
    print(step(.left), step(.right))
