# The jj and git jj-vet runs. The Nix package rewrites these two lines with
# store paths, because a git hook or the Nushell module runs with whatever PATH
# it was handed, and someone driving git may have no jj on theirs.
export const JJ = "jj"
export const GIT = "git"
