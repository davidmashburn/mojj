def adjust(mut first: Int, mut second: Int):
    first += 1
    second -= 1


def main():
    var left = 3
    adjust(left, left)
    print(left)
