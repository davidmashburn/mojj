emit=: 1!:2&2
emit 'J ',9!:14''
arms=: ]`+`*:`(3&{)
probe=: 3 : 0
  chosen=. y { arms
  emit 'each ',": (chosen `:0) 3
  emit 'fork ',": (chosen `:6) 3
)
probe 2 0 2
probe 2 1 2
check=: 3 : 0
  emit 'safe ',": (arms @. 0) 3
  try.
    value=. (arms @. 3) 3
    emit 'unexpected agenda success'
  catch.
    emit 'agenda error ',":13!:11''
  end.
  try.
    value=. (arms `:0) 3
    emit 'unexpected each success'
  catch.
    emit 'each error ',":13!:11''
  end.
)
check 0
2!:55''
