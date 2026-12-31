"""Inspect the current native session grammar before proposing any syntax."""
from mojj import Noun
from mojj._session import Session, evaluate, display
from mojj._syntax import parse, Part


def read[source: StringLiteral]():
    comptime ast = parse(String(source), True)
    var prefix = String(source) + " => "
    comptime if ast.error != "":
        print(prefix + ast.error)
    elif ast.part == Part.VERB:
        print(prefix + "verb")
    else:
        try:
            var env = Session()
            env.assign("list", Noun(7))
            display(evaluate[source, False](env), prefix)
        except err:
            print(prefix + "evaluation error " + String(err))


def main():
    read["[1, 2, 3] 9"]()
    read["[1,2,3]9"]()
    read["[ 1 , 2 , 3 ] 9"]()
    read["[1, 2, 3]"]()
    read["[1 2 3] 9"]()
    read["left 1 append 2 append 3 right 9"]()
    read["[1,2,3] , 9"]()
    read["[1, 2, 3] plus 9"]()
    read["[square, double]"]()
    read["[sin, cos]"]()
    read["[sin, cos] 0"]()
    read["([sin, cos]) 0"]()
    read["[square, double] 3"]()
    read["([square, double]) 3"]()
    read["[[1, 2], [3, 4]]"]()
    read["[[1, 2], [3, 4]] 9"]()
    read["[7]"]()
    read["[7] 9"]()
    read["[]"]()
    read["[] 9"]()
    read["2 [ 9"]()
    read["2 ] 9"]()
    read["([: square double) 3"]()
    read["1,2,3"]()
    read[", 2 2 reshape 1 2 3 4"]()
    read["1 2 ,. 3 4"]()
    read["1 2 ,: 3 4"]()
    read["list[1,2] 9"]()
    read["list [1,2] 9"]()
    read[";[1,2]"]()
    read[";[square,double] 3"]()
    read[";[[1,2],[3,4]]"]()
    read[";[]"]()
    read[";[7]"]()
