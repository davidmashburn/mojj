"""Compile named CLI frontier rules to a sparse, stable traversal."""
import json
import re
from dataclasses import dataclass

from mojj_worklist import NAME
from mojj_prompt import with_modifiers


@dataclass(frozen=True)
class Choice:
    highest_first: bool


@dataclass(frozen=True)
class Neighbors:
    choice: Choice
    footprint: str


@dataclass(frozen=True)
class Visit:
    neighbors: Neighbors


@dataclass(frozen=True)
class Traversal:
    visit: Visit


class FrontierRules:
    def __init__(self):
        self.rules = {}

    def _require(self, name, kind):
        rule = self.rules.get(name)
        if not isinstance(rule, kind):
            raise ValueError(f"expected a {kind.__name__.lower()} rule named {name}")
        return rule

    def parse(self, expression):
        words = expression.split()
        if words[:2] == ["oldest", "among"]:
            if words[2:] not in (["lowest"], ["highest"]):
                raise ValueError("expected 'oldest among lowest' or 'oldest among highest'")
            return Choice(words[2] == "highest")

        match = re.fullmatch(rf"unmarked neighbors of ({NAME}) under ({NAME})", " ".join(words))
        if match:
            choice, footprint = match.groups()
            return Neighbors(self._require(choice, Choice), footprint)

        match = re.fullmatch(rf"label ({NAME}) from ({NAME}) and enqueue ({NAME})", " ".join(words))
        if match:
            claimed, chosen, queued = match.groups()
            neighbors = self._require(claimed, Neighbors)
            if claimed != queued or neighbors.choice != self._require(chosen, Choice):
                raise ValueError("a visit must label and enqueue the same neighbors of the chosen site")
            return Visit(neighbors)

        if len(words) == 4 and words[1:] == ["until", "frontier", "empty"]:
            return Traversal(self._require(words[0], Visit))
        return None

    def define(self, name, expression):
        rule = self.parse(expression)
        if rule is None:
            return False
        self.rules[name] = rule
        return True

    def call(self, sentence, modifiers=None):
        """Recognize a complete dyadic rule application with noun operands."""
        words = sentence.split()
        positions = [i for i, word in enumerate(words) if word in self.rules]
        if not positions:
            return None
        if len(positions) != 1 or positions[0] in (0, len(words) - 1):
            raise ValueError("expected a left noun, a frontier rule and a right noun")
        i = positions[0]
        rule = self.rules[words[i]]
        def operand(parts):
            source = " ".join(parts)
            if len(parts) != 1 and not (source.startswith("(") and source.endswith(")")):
                raise ValueError("group a compound frontier operand in parentheses")
            return f"evaluate[{json.dumps(with_modifiers(source, modifiers or {}))}](env)"

        left, right = operand(words[:i]), operand(words[i + 1:])
        if isinstance(rule, Choice):
            # Gather priorities in arrival order. Argmin/argmax returns the first tie.
            return f"frontier_choice[{rule.highest_first}]({left}, {right})"
        if isinstance(rule, Traversal):
            neighbors = rule.visit.neighbors
            function = f"footprint_flood[{neighbors.choice.highest_first}]"
        elif isinstance(rule, Neighbors):
            neighbors = rule
            function = "footprint_neighbors"
        else:
            raise ValueError("a visit takes noun arguments after composition with until frontier empty")
        return (f"{function}({left}, {right}, "
                f"env.lookup({json.dumps(neighbors.footprint)}))")
