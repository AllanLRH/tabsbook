typst := env("TYPST", "typst")
out := "tests/out"

# List the commands
default:
    @just --list

# Run the tests, against another Typst with e.g. TYPST="mise x typst@0.14.2 -- typst"
test *args:
    uvx --with pdfplumber pytest -p no:cacheprovider tests {{ args }}

# Try 100 random tables, or those from a number on: just fuzz 1234 500. Repeat one: just fuzz 1234
fuzz *numbers:
    TYPST="{{ typst }}" uv run tests/fuzz.py {{ numbers }}

# Measure the LaTeX cases again and save the results (fetches Tectonic with mise)
reference:
    uv run tests/measure.py

# Make an image of a case with LaTeX on the left and Typst on the right
compare name:
    mkdir -p {{ out }}
    mise x github:tectonic-typesetting/tectonic@0.17.0 -- tectonic -o {{ out }} tests/cases/{{ name }}.tex
    pdftoppm -r 200 -png -singlefile {{ out }}/{{ name }}.pdf {{ out }}/{{ name }}-latex
    {{ typst }} compile --root . --ppi 200 tests/cases/{{ name }}.typ {{ out }}/{{ name }}-typst.png
    magick {{ out }}/{{ name }}-latex.png {{ out }}/{{ name }}-typst.png +append {{ out }}/{{ name }}.png
    @echo {{ out }}/{{ name }}.png

# Rebuild the README images and docs/comparison.pdf (fetches Tectonic and booktyps)
docs:
    mkdir -p {{ out }}
    # The red copy goes under the Typst tables to show where they differ
    sed 's/^.begin{document}/\\usepackage{xcolor}&\\color{red}/' docs/stations/latex.tex > {{ out }}/latex-red.tex
    mise x github:tectonic-typesetting/tectonic@0.17.0 -- tectonic -o {{ out }} docs/stations/latex.tex
    mise x github:tectonic-typesetting/tectonic@0.17.0 -- tectonic -o {{ out }} {{ out }}/latex-red.tex
    mise x github:tectonic-typesetting/tectonic@0.17.0 -- tectonic -o {{ out }} docs/fractions.tex
    mise x github:tectonic-typesetting/tectonic@0.17.0 -- tectonic -o {{ out }} docs/vertical-rule.tex
    uv run --with pdfplumber docs/measure.py
    {{ typst }} compile --root . --ppi 200 docs/example.typ docs/example.png
    {{ typst }} compile --root . --ppi 200 docs/comparison-image.typ docs/comparison.png
    {{ typst }} compile --root . --ppi 200 docs/spacing-image.typ docs/spacing.png
    {{ typst }} compile --root . docs/comparison.typ docs/comparison.pdf

# Link this folder as @local/tabsbook:0.1.0
install:
    mkdir -p "{{ data_directory() }}/typst/packages/local/tabsbook"
    ln -sfn "{{ justfile_directory() }}" "{{ data_directory() }}/typst/packages/local/tabsbook/0.1.0"
