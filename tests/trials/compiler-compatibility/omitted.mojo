union Entry:
    case empty()
    case pair(Int, Int)


def main():
    var entry: Entry = .empty()
    match entry:
        case .pair(first, second):
            print(first, second)
    print("continued")
