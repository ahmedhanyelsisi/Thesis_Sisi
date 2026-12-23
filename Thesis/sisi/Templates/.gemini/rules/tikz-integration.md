# Rule: tikz-page Integration for Thesis

When the user asks to integrate or configure the `tikz-page` package for their thesis layout, follow these steps:

1.  **Include the Package**: Ensure `\RequirePackage{tikz-page}` is added to the thesis `.cls` or `.sty` file.
2.  **Define Layout Macro**: Define the `\tikzpagelayout` macro with the required TikZ drawing commands for the background layout.
    *   Use absolute anchors like `(page.left northwest)`, `(page.header southwest)`, etc.
    *   Example:
        ```latex
        \newcommand{\tikzpagelayout}{
          % Custom TikZ drawing commands here
          % \tpshowframes % uncomment to debug anchor boxes
        }
        ```
3.  **Configure Page Styles**: Ensure the thesis page styles (using `fancyhdr` or similar) call `\tikzpage` in the header. `tikz-page` overrides `plain` and `empty` styles by default, but for custom styles, explicitly add `\chead{\tikzpage}`.
    *   Example:
        ```latex
        \fancypagestyle{thesis}{
          \fancyhf{}
          \chead{\tikzpage}
          % other header/footer config
        }
        \pagestyle{thesis}
        ```
4.  **Package Location**: Make sure `tikz-page.sty` is available in the LaTeX search path (e.g., same folder or in `texmf` tree).
