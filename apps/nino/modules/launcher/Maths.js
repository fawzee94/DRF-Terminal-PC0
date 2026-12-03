// Maths: quick sums typed into the launcher. evaluate() reads only the
// grammar below — nothing typed ever runs as code — and format() turns
// the answer into what's shown and copied. Pure functions.
//
// Grammar, loosest first:
//   sum     = product (("+" | "-") (share | product))*
//   share   = atom "%"   — right after + or −, and the end of that term:
//             a share of the left side (50 + 10% = 55)
//   product = negated (("*" | "/") negated)*
//   negated = "-" negated | power
//   power   = percent ("^" negated)?          (right to left: 2^3^2 = 512)
//   percent = atom "%"?                        (20% = 0.2)
//   atom    = number | "(" sum ")" | "sqrt" "(" sum ")"

// Tokens: a number (dot decimals), sqrt, or one operator / bracket...
const tokenPattern = /^\s*(\d+(?:\.\d+)?|\.\d+|sqrt|[-+*\/^%()])/;

// The answer to a sum, or null: not a sum (a lone number, a word), not
// finished, or no finite answer...
function evaluate(text) {
    const tokens = tokenize(text);
    if (tokens === null || tokens.length === 0) return null;
    const state = { tokens: tokens, at: 0, operators: 0 };
    let value;
    try {
        value = sum(state);
    } catch (e) {
        return null; // bad grammar, or brackets nested past the stack
    }
    if (state.at !== tokens.length || state.operators === 0 || !isFinite(value)) return null;
    return value;
}

// sum = product (("+" | "-") (share | product))*
function sum(state) {
    let value = product(state);
    while (peek(state) === "+" || peek(state) === "-") {
        const op = take(state);
        state.operators++;
        const part = isShare(state) ? value * share(state) / 100 : product(state);
        value = op === "+" ? value + part : value - part;
    }
    return value;
}

// share = atom "%": the percentage itself (the caller takes it of the left)...
function share(state) {
    const value = atom(state);
    take(state); // the "%"
    state.operators++;
    return value;
}

// product = negated (("*" | "/") negated)*
function product(state) {
    let value = negated(state);
    while (peek(state) === "*" || peek(state) === "/") {
        const op = take(state);
        state.operators++;
        const right = negated(state);
        value = op === "*" ? value * right : value / right;
    }
    return value;
}

// negated = "-" negated | power (a lone minus isn't a sum: -5 is a number)...
function negated(state) {
    if (peek(state) !== "-") return power(state);
    take(state);
    return -negated(state);
}

// power = percent ("^" negated)?
function power(state) {
    const base = percent(state);
    if (peek(state) !== "^") return base;
    take(state);
    state.operators++;
    return Math.pow(base, negated(state));
}

// percent = atom "%"?
function percent(state) {
    const value = atom(state);
    if (peek(state) !== "%") return value;
    take(state);
    state.operators++;
    return value / 100;
}

// atom = number | "(" sum ")" | "sqrt" "(" sum ")"
function atom(state) {
    const token = take(state);
    if (token === "sqrt") {
        expect(state, "(");
        state.operators++;
        const inner = sum(state);
        expect(state, ")");
        return Math.sqrt(inner);
    }
    if (token === "(") {
        const inner = sum(state);
        expect(state, ")");
        return inner;
    }
    if (token !== undefined && /^[\d.]/.test(token)) return parseFloat(token);
    throw new Error("expected a number");
}

// Is what comes next a share — one atom, then "%", then the term ends?
// The atom is skipped by counting brackets, never computed: computing it
// here and again in sum() doubled the work with every nested bracket...
function isShare(state) {
    const after = skipAtom(state.tokens, state.at);
    if (after === -1 || state.tokens[after] !== "%") return false;
    const next = state.tokens[after + 1];
    return next === undefined || next === ")" || next === "+" || next === "-";
}

// The next token must be this one...
function expect(state, token) {
    if (take(state) !== token) throw new Error(`expected ${token}`);
}

// What's shown and copied: whole numbers exactly (below 10^15, where
// they're still exact), anything else up to 10 significant digits, no
// float noise...
function format(value) {
    if (Number.isInteger(value) && Math.abs(value) < 1e15) return String(value);
    return String(Number(value.toPrecision(10)));
}

// Where the atom starting at token `at` ends (the token after it), or −1
// if there's no whole atom there: a number, or "(" / "sqrt(" up to its
// matching ")"...
function skipAtom(tokens, at) {
    let i = tokens[at] === "sqrt" ? at + 1 : at;
    if (tokens[i] === undefined) return -1;
    if (tokens[i] !== "(") return /^[\d.]/.test(tokens[i]) && i === at ? at + 1 : -1;
    for (let depth = 0; i < tokens.length; i++) {
        if (tokens[i] === "(") depth++;
        else if (tokens[i] === ")" && --depth === 0) return i + 1;
    }
    return -1;
}

// The text as tokens, or null if anything in it isn't one (a comma, a word)...
function tokenize(text) {
    const tokens = [];
    let rest = text;
    let match;
    // One token off the front at a time, until none fits...
    while ((match = tokenPattern.exec(rest)) !== null) {
        tokens.push(match[1]);
        rest = rest.slice(match[0].length);
    }
    return rest.trim() === "" ? tokens : null;
}

// The next token, without taking it (undefined at the end)...
function peek(state) {
    return state.tokens[state.at];
}

// Take the next token (undefined at the end)...
function take(state) {
    return state.tokens[state.at++];
}

function runSelfCheck() {
    const shown = text => format(evaluate(text));
    // Sums, order of operations, powers, roots...
    assertEqual(["12*7.5", "2+3*4", "(2+3)*4", "2^10", "2^3^2", "-2^2", "sqrt(9)", "27^(1/3)", " 1 + 1 "].map(shown),
        ["90", "14", "20", "1024", "512", "-4", "3", "3", "2"], "sums");
    // Percent, calculator style: of what's on the left after + or −, else /100...
    assertEqual(["50 + 10%", "50-10%", "2*3 + 10%", "50 + (5+5)%", "50 * 20%", "20%"].map(shown),
        ["55", "45", "6.6", "55", "10", "0.2"], "percent");
    // Not a sum, half-typed, or no finite answer → null...
    const nothing = ["12", "fi", "12*", "(3+", "sqrt(", "1/0", "sqrt(-1)", "7,5+1", "2 3", "alert(1)", "", "10^400"];
    assertEqual(nothing.map(evaluate), nothing.map(() => null), "not sums");
    // Deep brackets around a lone number: no operator, so nothing — and no throw...
    assertEqual(evaluate("(".repeat(200) + "1" + ")".repeat(200)), null, "deep brackets");
    assertEqual(typeof evaluate("9".repeat(200) + "+1"), "number", "long number");
    // Shown: 10 significant digits, no float noise, exponents when huge or tiny...
    assertEqual([format(0.1 + 0.2), format(1 / 3), format(1024), format(1e300), format(1e-20)],
        ["0.3", "0.3333333333", "1024", "1e+300", "1e-20"], "format");
    // Brackets after + or − stay fast, finished or not (a probe for a share
    // must not re-parse them: that doubled the work per level)...
    const started = Date.now();
    evaluate("1+(".repeat(25));
    assertEqual(format(evaluate("1+(".repeat(25) + "1" + ")".repeat(25))), "26", "nested sum");
    evaluate("1+sqrt(".repeat(25) + "1" + ")".repeat(25));
    assertEqual(Date.now() - started < 200, true, "nested brackets under 200 ms");
    // Whole numbers are shown exactly (a copied total is never rounded)...
    assertEqual([format(123456789012), format(-98765432109), format(1e15)], ["123456789012", "-98765432109", "1000000000000000"], "whole numbers");
    console.log("Maths self-check passed");
}

// Throw-on-mismatch: console.assert never fails a run (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Maths self-check] ${label}: got ${a}, expected ${e}`);
}

// Only when run directly by node — `require` doesn't exist in QML...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
