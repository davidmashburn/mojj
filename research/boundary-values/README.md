# Select a second integral from two positions

A sensor may give two positions without measuring a slope. If we know
$p''(x)=x$, then $p(6)=42$ and $p(12)=300$ suffice. Start with $F(x)=x^3/6$,
a particular second integral. The residual positions are $42-36=6$ and
$300-288=12$. The line through $(6,6)$ and $(12,12)$ is $y=x$, so the
curve is $x^3/6+x$. The [one-point method](../anchoring/README.md) gives
the same result with value 42 and slope 19 at 6.

For any polynomial acceleration, take the second integral F with both
constants zero. The correction has zero second derivative, so it is a line.

```text
left  = u - F(a)
right = v - F(b)
slope = (right - left) / (b - a)
p(x)  = F(x) + slope*x + (left - slope*a)
```

Check for identical times first. Equal positions then leave a slope
unknown. Different positions contradict each other. A [displacement](../endpoints/README.md)
alone also falls short. Moving both positions up by 5 keeps the change
at 258 while raising the entire curve by 5.

For a Poem experiment, give this selector two explicit point pairs.
Keep it separate from the one-point selector, where the third number
means slope. No session symbols or general equation solver are needed.
Use the one-point method first because it works at every tested depth.
Add this special case if users have measurements at different times.

Run `python3 -B research/boundary-values/trial.py` from the planning tree.
The [exact rational trial](trial.py) reconstructed 450 curves in both
endpoint orders, compared them with the value-and-slope method and
checked 2,250 values against ordinary polynomial evaluation. It also
checks the two coincident cases and the displacement example.

This is a Python reference. It does not implement a Poem selector or
establish machine arithmetic safety. With $a=2^{32}$ the curve
$p(x)=x^2-ax$ has positions 0 and $a+1$ at $a$ and $a+1$. The positions
and coefficients fit Int64, but the intermediate $F(a)=2^{64}$ does not.
