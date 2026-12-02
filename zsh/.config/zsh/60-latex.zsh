# LaTeX always runs in a persistent TeX Live container (one per project): ~/.local/bin/latexmk, pdflatex... are
# shims for latex-docker (see its header). LATEX_DOCKER=0 <cmd> uses the host tool.
alias texshell='latex-docker --shell'   # bash in the container, project mounted
alias texpull='latex-docker --pull'     # update the image
alias texstop='latex-docker --stop'   # stop the containers (they start again on demand)
