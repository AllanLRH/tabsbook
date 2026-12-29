typst := env("TYPST", "typst")
out := "tests/out"

# List the commands
default:
    @just --list

# Run the tests, against another Typst with e.g. TYPST="mise x typst@0.14.2 -- typst"
test *args:
    uvx --with pdfplumber pytest -p no:cacheprovider tests {{ args }}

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

# Rebuild the README image
docs:
    {{ typst }} compile --root . --ppi 200 docs/example.typ docs/example.png

# Link this folder as @local/tabsbook:0.1.0
install:
    mkdir -p "{{ data_directory() }}/typst/packages/local/tabsbook"
    ln -sfn "{{ justfile_directory() }}" "{{ data_directory() }}/typst/packages/local/tabsbook/0.1.0"
