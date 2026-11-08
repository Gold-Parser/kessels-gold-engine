// Tree utilities: walking, visiting, searching, text extraction and S-expressions.
//
// An add-on: nothing in the engine core uses it. Every method is iterative, so very deep trees (long
// left-recursive chains) are safe. Identical in design in every language port; see docs/TREE.md.
using System.Text;

namespace Kessels.Gold.Engine;

/// <summary>Static helpers over parse trees.</summary>
public static class Tree
{
    /// <summary>Every token of the tree, parents before children, children in order (pre-order).</summary>
    public static IEnumerable<Token> Walk(Token root)
    {
        var stack = new Stack<Token>();
        stack.Push(root);
        while (stack.Count > 0)
        {
            var token = stack.Pop();
            yield return token;
            for (int i = token.Children.Count - 1; i >= 0; i--)
            {
                stack.Push(token.Children[i]);
            }
        }
    }

    /// <summary>
    /// Depth-first visit with callbacks. <paramref name="enter"/> runs before the children; returning false skips
    /// them (<paramref name="leave"/> still runs). <paramref name="leave"/> runs after the children. Either may be null.
    /// </summary>
    public static void Visit(Token root, Func<Token, bool>? enter = null, Action<Token>? leave = null)
    {
        var stack = new Stack<(Token Token, bool Leaving)>();
        stack.Push((root, false));
        while (stack.Count > 0)
        {
            var (token, leaving) = stack.Pop();
            if (leaving)
            {
                leave?.Invoke(token);
                continue;
            }
            bool descend = enter is null || enter(token);
            stack.Push((token, true));
            if (descend)
            {
                for (int i = token.Children.Count - 1; i >= 0; i--)
                {
                    stack.Push((token.Children[i], false));
                }
            }
        }
    }

    /// <summary>The terminals of the tree in source order.</summary>
    public static IEnumerable<Token> Terminals(Token root) => Walk(root).Where(token => !token.IsReduction);

    /// <summary>The texts of all terminals concatenated (no separators).</summary>
    public static string Text(Token root)
    {
        var sb = new StringBuilder();
        foreach (var token in Terminals(root))
        {
            sb.Append(token.DataText());
        }
        return sb.ToString();
    }

    /// <summary>Name of the token's symbol (for a reduction: the rule's nonterminal).</summary>
    public static string SymbolName(Grammar grammar, Token token) => grammar.NameOf(token.Symbol);

    /// <summary>All tokens (pre-order) for which the predicate is true.</summary>
    public static List<Token> FindAll(Token root, Func<Token, bool> predicate) => Walk(root).Where(predicate).ToList();

    /// <summary>The first token (pre-order) for which the predicate is true, else null.</summary>
    public static Token? FindFirst(Token root, Func<Token, bool> predicate) => Walk(root).FirstOrDefault(predicate);

    /// <summary>The direct children whose symbol is called <paramref name="name"/>.</summary>
    public static List<Token> ChildrenNamed(Grammar grammar, Token token, string name) =>
        token.Children.Where(child => SymbolName(grammar, child) == name).ToList();

    /// <summary>The first direct child whose symbol is called <paramref name="name"/>, else null.</summary>
    public static Token? ChildNamed(Grammar grammar, Token token, string name) =>
        token.Children.FirstOrDefault(child => SymbolName(grammar, child) == name);

    /// <summary>
    /// The tree as an S-expression. A reduction is <c>(Name child ...)</c> with spaces in the name written as
    /// <c>_</c>; a terminal is its text. Text is written bare when it is non-empty and made of the characters
    /// <c>!</c>..<c>~</c> except <c>( ) " ; \</c>; otherwise it is double-quoted with <c>\"</c>, <c>\\</c>,
    /// <c>\n</c>, <c>\r</c> and <c>\t</c> escapes.
    /// <paramref name="pretty"/> puts every child of a reduction that has a reduction child on its own line,
    /// indented two spaces per level; a reduction whose children are all terminals stays on one line.
    /// </summary>
    public static string ToSexp(Grammar grammar, Token root, bool pretty = false)
    {
        var sb = new StringBuilder();
        var stack = new Stack<SexpFrame>();
        if (root.IsReduction)
        {
            Open(grammar, sb, stack, root, 0, false, pretty);
        }
        else
        {
            sb.Append(Atom(root.DataText() ?? ""));
        }
        while (stack.Count > 0)
        {
            var frame = stack.Peek();
            if (frame.Next >= frame.Token.Children.Count)
            {
                sb.Append(')');
                stack.Pop();
                continue;
            }
            var child = frame.Token.Children[frame.Next++];
            if (child.IsReduction)
            {
                if (!frame.Block)
                {
                    sb.Append(' ');
                }
                Open(grammar, sb, stack, child, frame.Indent + 1, frame.Block, pretty);
            }
            else if (frame.Block)
            {
                sb.Append('\n').Append(' ', (frame.Indent + 1) * 2).Append(Atom(child.DataText() ?? ""));
            }
            else
            {
                sb.Append(' ').Append(Atom(child.DataText() ?? ""));
            }
        }
        return sb.ToString();
    }

    /// <summary><paramref name="value"/> as an S-expression atom: bare when safe, otherwise quoted and escaped.</summary>
    public static string Atom(string value)
    {
        bool bare = value.Length > 0;
        foreach (char c in value)
        {
            if (c < '!' || c > '~' || "()\";\\".Contains(c))
            {
                bare = false;
                break;
            }
        }
        if (bare)
        {
            return value;
        }
        return "\"" + value.Replace("\\", "\\\\").Replace("\"", "\\\"").Replace("\n", "\\n").Replace("\r", "\\r")
            .Replace("\t", "\\t") + "\"";
    }

    /// <summary>An open reduction: next child index, indent, and whether its children go on their own lines.</summary>
    private sealed class SexpFrame(Token token, int indent, bool block)
    {
        public Token Token { get; } = token;
        public int Indent { get; } = indent;
        public bool Block { get; } = block;
        public int Next { get; set; }
    }

    private static void Open(Grammar grammar, StringBuilder sb, Stack<SexpFrame> stack, Token token, int indent,
        bool newline, bool pretty)
    {
        bool block = pretty && token.Children.Any(child => child.IsReduction);
        if (newline)
        {
            sb.Append('\n').Append(' ', indent * 2);
        }
        sb.Append('(').Append(Atom(SymbolName(grammar, token).Replace(' ', '_')));
        stack.Push(new SexpFrame(token, indent, block));
    }
}
