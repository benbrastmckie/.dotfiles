# Git version control configuration.
{ pkgs, ... }:
{
  programs.git = {
    enable = true;
    settings = {
      user.name = "benbrastmckie";
      user.email = "64314593+benbrastmckie@users.noreply.github.com";
      # HTTPS fetches of private GitHub repositories (Lake dependency pins, for one) authenticate
      # with the gh login. Without a helper git falls through to SSH_ASKPASS, a graphical prompt
      # that a non-interactive shell waits on indefinitely.
      credential."https://github.com".helper = "!${pkgs.gh}/bin/gh auth git-credential";
    };
    signing.format = null;
  };
}
