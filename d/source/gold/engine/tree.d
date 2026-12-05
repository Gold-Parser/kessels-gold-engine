// Tree utilities: walking, visiting, searching, text extraction and S-expressions.
//
// An add-on: nothing in the engine core uses it. Every function is iterative, so very deep trees (long
// left-recursive chains) are safe. Identical in design in every language port; see docs/TREE.md.
module gold.engine.tree;

import std.array : appender, replace;

import gold.engine.grammar;
import gold.engine.token;

/// Lazy pre-order walk of a tree (a D input range): parents before children, children in order.
struct TreeWalk
{
    private Token[] _stack;

    private this(Token root)
    {
        _stack = [root];
    }

    bool empty() const @property { return _stack.length == 0; }

    Token front() @property { return _stack[$ - 1]; }

    void popFront()
    {
        auto token = _stack[$ - 1];
        _stack.length = _stack.length - 1;
        foreach_reverse (child; token.children)
        {
            _stack ~= child;
        }
    }
}

/// Every token of the tree, parents before children, children in order (pre-order).
TreeWalk walk(Token root)
{
    return TreeWalk(root);
}

/// Depth-first visit with callbacks. `enter` runs before the children; returning false skips them (`leave` still
/// runs). `leave` runs after the children. Either may be null.
void visit(Token root, bool delegate(Token) enter = null, void delegate(Token) leave = null)
{
    struct Frame
    {
        Token token;
        bool leaving;
    }

    Frame[] stack = [Frame(root, false)];
    while (stack.length > 0)
    {
        auto frame = stack[$ - 1];
        stack.length = stack.length - 1;
        if (frame.leaving)
        {
            if (leave !is null)
            {
                leave(frame.token);
            }
            continue;
        }
        bool descend = enter is null || enter(frame.token);
        stack ~= Frame(frame.token, true);
        if (descend)
        {
            foreach_reverse (child; frame.token.children)
            {
                stack ~= Frame(child, false);
            }
        }
    }
}

/// The terminals of the tree in source order.
Token[] terminals(Token root)
{
    Token[] result;
    foreach (token; walk(root))
    {
        if (!token.isReduction)
        {
            result ~= token;
        }
    }
    return result;
}

/// The texts of all terminals concatenated (no separators).
string textOf(Token root)
{
    auto sb = appender!string;
    foreach (token; terminals(root))
    {
        sb ~= token.dataText;
    }
    return sb[];
}

/// Name of the token's symbol (for a reduction: the rule's nonterminal).
string symbolName(Grammar grammar, Token token)
{
    return grammar.nameOf(token.symbol);
}

/// All tokens (pre-order) for which the predicate is true.
Token[] findAll(Token root, bool delegate(Token) predicate)
{
    Token[] result;
    foreach (token; walk(root))
    {
        if (predicate(token))
        {
            result ~= token;
        }
    }
    return result;
}

/// The first token (pre-order) for which the predicate is true, else null.
Token findFirst(Token root, bool delegate(Token) predicate)
{
    foreach (token; walk(root))
    {
        if (predicate(token))
        {
            return token;
        }
    }
    return null;
}

/// The direct children whose symbol is called `name`.
Token[] childrenNamed(Grammar grammar, Token token, string name)
{
    Token[] result;
    foreach (child; token.children)
    {
        if (symbolName(grammar, child) == name)
        {
            result ~= child;
        }
    }
    return result;
}

/// The first direct child whose symbol is called `name`, else null.
Token childNamed(Grammar grammar, Token token, string name)
{
    foreach (child; token.children)
    {
        if (symbolName(grammar, child) == name)
        {
            return child;
        }
    }
    return null;
}

/// The tree as an S-expression. A reduction is `(Name child ...)` with spaces in the name written as `_`; a terminal
/// is its text. Text is written bare when it is non-empty and made of the characters `!`..`~` except `( ) " ; \`;
/// otherwise it is double-quoted with `\"`, `\\`, `\n`, `\r` and `\t` escapes.
/// `pretty` puts every child of a reduction that has a reduction child on its own line, indented two spaces per
/// level; a reduction whose children are all terminals stays on one line.
string toSexp(Grammar grammar, Token root, bool pretty = false)
{
    struct Frame
    {
        Token token;
        int indent;
        bool block;
        size_t next;
    }

    auto sb = appender!string;
    Frame[] stack;

    void spaces(int count)
    {
        foreach (_; 0 .. count)
        {
            sb ~= ' ';
        }
    }

    void open(Token token, int indent, bool newline)
    {
        bool block = false;
        if (pretty)
        {
            foreach (child; token.children)
            {
                if (child.isReduction)
                {
                    block = true;
                    break;
                }
            }
        }
        if (newline)
        {
            sb ~= '\n';
            spaces(indent * 2);
        }
        sb ~= '(';
        sb ~= atom(symbolName(grammar, token).replace(" ", "_"));
        stack ~= Frame(token, indent, block, 0);
    }

    if (root.isReduction)
    {
        open(root, 0, false);
    }
    else
    {
        sb ~= atom(root.dataText);
    }
    while (stack.length > 0)
    {
        auto frame = &stack[$ - 1];
        if (frame.next >= frame.token.children.length)
        {
            sb ~= ')';
            stack.length = stack.length - 1;
            continue;
        }
        auto child = frame.token.children[frame.next++];
        bool block = frame.block;
        int indent = frame.indent;
        if (child.isReduction)
        {
            if (!block)
            {
                sb ~= ' ';
            }
            open(child, indent + 1, block);
        }
        else if (block)
        {
            sb ~= '\n';
            spaces((indent + 1) * 2);
            sb ~= atom(child.dataText);
        }
        else
        {
            sb ~= ' ';
            sb ~= atom(child.dataText);
        }
    }
    return sb[];
}

/// `value` as an S-expression atom: bare when safe, otherwise quoted and escaped.
string atom(string value)
{
    bool bare = value.length > 0;
    foreach (char c; value)
    {
        if (c < '!' || c > '~' || c == '(' || c == ')' || c == '"' || c == ';' || c == '\\')
        {
            bare = false;
            break;
        }
    }
    if (bare)
    {
        return value;
    }
    return "\"" ~ value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\r", "\\r")
        .replace("\t", "\\t") ~ "\"";
}
