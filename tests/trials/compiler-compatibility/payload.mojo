union Entry:
    case empty()
    case pair(Int, Int)


def show(entry: Entry):
    match entry:
        case .empty():
            print("empty")
        case .pair(first, second):
            print(first, second)


def main():
    show(.pair(3, -7))
    show(.empty())
