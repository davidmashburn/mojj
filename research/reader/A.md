# Predict the result · A

Choose **a**, **b**, **c** or **?** (unsure) for each result, in order. Use only this sheet.
Brackets show data on this sheet. For arrays, choose the **row count, first row**.

- `right` keeps the input. `square` squares and `double` doubles each number.
- `f of g` means f(g(x)). `minus g` means x − g(x).
- `f laminate g` stacks f(x) above g(x). Two numbers make a pair, two vectors make two rows.
- `rank 0` and `derivative` modify the preceding word or parenthesized phrase before other operations.
  Rank zero runs it per number. Collect numbers into a vector or pairs into rows, in order.
- `^` means power. The slope of t² is 2t and of t⁴ is 4t³. `D[t1 -> formula](x)` takes the slope at x.
- In a view, X or x is the input. `«f»(a,b)` calls f with a then b.
  `rank{0}[M=0](X){y6 → …}` runs the body per number. Any numbered y names that number.

```text
   Source                          Input    Choices
1  (square laminate right) rank 0  [2 3 5]  a 2, [4 9 25]  b 3, [4 2]      c 3, [2 4]
   rank{0}[M=0](X){y6 → «laminate»(«square»(y6), «right»(y6))}
2  (square of square) derivative   3        a 108          b 36            c 18
3  minus (square of double)        3        a −33          b 33            c −15
   «minus»(X, «square»(«double»(X)))
4  right laminate square rank 0    [3 4 5]  a 3, [3 9]     b 2, [9 16 25]  c 2, [3 4 5]
5  square of square derivative     4        a 32           b 256           c 64
   D[t1 -> t1^2](x)^2
6  minus (double of square)        4        a −60          b −28           c 28
```
