def adjust(mut first: Int, mut second: Int):
    first += 1
    second -= 1


def main():
    var left = 3
    var right = 7
    adjust(left, right)
    print(left, right)
