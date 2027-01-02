{ pkgs, ... }:
let
  # 既定(disable)では Google の文節候補にカタカナのみの文節(ボタン/タブ等)が含まれると
  # その組み合わせごと捨てられ、「ついかぼたん」が「追加牡丹」になる。
  # 注意: Google キャッシュにはフィルタ後の候補が保存されるため、変更時は /tmp/yaskkserv2.cache を消す。
  yaskkserv2Conf = pkgs.writeText "yaskkserv2.conf" ''
    google-insert-katakana-only-candidate = enable
  '';
in
{
  # primaryUserの設定（darwin-rebuildを実行するユーザー）
  system.primaryUser = "happy";

  # nix自体の設定
  nix = {
    optimise.automatic = true;
    settings = {
      experimental-features = "nix-command flakes";
      max-jobs = 8;
      # Cachix設定（マシン全体でキャッシュを使用可能にする）
      extra-substituters = [
        "https://happy663.cachix.org"
        "https://nix-community.cachix.org"
      ];
      extra-trusted-public-keys = [
        "happy663.cachix.org-1:QZP/lx8Sric/M5NWPa3V/l4AS3gpFAKzIuD7/UwG8iE="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      ];
      trusted-users = [
        "root"
        "@admin"
        "happy"
      ];
      narinfo-cache-negative-ttl = 0; # ネガティブキャッシュのTTLを1時間に設定
    };
  };
  # services.nix-daemon.enable = true;


  # システムの設定（nix-darwinが効いているかのテスト）
  system = {
    stateVersion = 6;

    defaults = {
      NSGlobalDomain = {
        AppleShowAllExtensions = true;
        ApplePressAndHoldEnabled = false; # キーリピートを有効にする（長押しの特殊文字入力を無効化）
        InitialKeyRepeat = 10; # キーリピート開始までの時間（デフォルトは25、小さいほど速く開始）
        KeyRepeat = 1; # キーリピートの速度（デフォルトは6、小さいほど速い）
        NSAutomaticCapitalizationEnabled = false; # 自動大文字化を無効
        NSAutomaticDashSubstitutionEnabled = false; # 自動ダッシュ置換を無効
        NSAutomaticPeriodSubstitutionEnabled = false; # 自動ピリオド置換を無効
        NSAutomaticQuoteSubstitutionEnabled = false; # 自動引用符置換を無効
        NSAutomaticSpellingCorrectionEnabled = false; # 自動スペルチェックを無効
        NSNavPanelExpandedStateForSaveMode = true; # 保存ダイアログを拡張表示
        NSNavPanelExpandedStateForSaveMode2 = true;
        PMPrintingExpandedStateForPrint = true; # 印刷ダイアログを拡張表示
        PMPrintingExpandedStateForPrint2 = true;
        NSDocumentSaveNewDocumentsToCloud = false; # 新規ドキュメントをiCloudに保存しない
        AppleShowScrollBars = "Always"; # スクロールバーを常に表示
        NSScrollAnimationEnabled = true; # スクロールアニメーションを有効化
        AppleScrollerPagingBehavior = true; # ページ単位スクロールを有効化
        NSTableViewDefaultSizeMode = 2; # サイドバー項目のサイズ
        AppleInterfaceStyleSwitchesAutomatically = true; # 自動ダークモード切替を無効化
        _HIHideMenuBar = false; # メニューバーを隠す
        "com.apple.sound.beep.feedback" = 0; # 警告音を無効化
        "com.apple.sound.beep.volume" = 0.0; # 警告音の音量を0に設定
      };

      finder = {
        AppleShowAllFiles = true;
        AppleShowAllExtensions = true;
        _FXShowPosixPathInTitle = true; # Finderのタイトルバーにフルパスを表示
        FXDefaultSearchScope = "SCcf"; # 検索時のデフォルトをカレントディレクトリに
        FXEnableExtensionChangeWarning = false; # 拡張子変更時の警告を無効
        QuitMenuItem = true; # Finderの終了メニューを表示
        ShowPathbar = true; # パスバーを表示
        ShowStatusBar = true; # ステータスバーを表示
        FXPreferredViewStyle = "Nlsv"; # リスト表示をデフォルトに設定
        CreateDesktop = true; # デスクトップアイコンを表示
        NewWindowTarget = "Home";
      };

      dock = {
        autohide = true;
        show-recents = false;
        orientation = "bottom";
        tilesize = 60; # Dockアイコンのサイズ
        magnification = false; # マウスオーバー時の拡大を有効
        largesize = 64; # 拡大時のサイズ
        mineffect = "scale"; # 最小化エフェクト
        minimize-to-application = true; # アプリケーションアイコンに最小化
        launchanim = true; # 起動アニメーション
        show-process-indicators = true; # 実行中インジケータを表示
        static-only = false; # 開いているアプリのみ表示
        persistent-apps = [
          # {
          #   app = "/Applications/Google Chrome.app";
          # }
          # {
          #   app = "/Applications/WezTerm.app";
          # }
          # {
          #   app = "/Applications/Slack.app";
          # }
          {
            app = "/Applications/Ghostty.app";
          }
          {
            app = "/Applications/Vivaldi.app";
          }
        ]; # 常駐アプリなし
        mru-spaces = false; # 最近使用したスペースを並べ替えない
        expose-animation-duration = 0.1; # Exposéアニメーション速度
        expose-group-apps = true; # アプリケーションごとにウィンドウをグループ化
        mouse-over-hilite-stack = true; # スタックにカーソルを合わせたときハイライト
        wvous-tl-corner = 2; # 左上ホットコーナー：Mission Control
        wvous-tr-corner = 4; # 右上ホットコーナー：デスクトップ
        wvous-bl-corner = 3; # 左下ホットコーナー：アプリケーションウィンドウ
        wvous-br-corner = 5; # 右下ホットコーナー：スクリーンセーバー
      };

      screencapture = {
        location = "~/screencapture"; # スクリーンショットの保存先
        type = "png"; # スクリーンショットの形式
        disable-shadow = true; # ウィンドウのスクリーンショットで影を表示
        include-date = true; # ファイル名に日付を含める
        show-thumbnail = false; # サムネイルを表示
      };

      trackpad = {
        Clicking = true; # タップでクリック
        TrackpadThreeFingerDrag = true; # 3本指ドラッグ
        TrackpadRightClick = true; # 2本指クリックで右クリック
      };

      menuExtraClock = {
        Show24Hour = true; # 24時間表示
        ShowDate = 1; # 日付を表示
        ShowDayOfWeek = true; # 曜日を表示
        ShowSeconds = false; # 秒を表示しない
        IsAnalog = false; # デジタル表示
      };


      # コントロールセンター設定
      # ControlCenter = {
      #   BatteryShowPercentage = true; # バッテリー残量をパーセントで表示
      # };


      # CustomUserPreferences = {
      #   "com.apple.symbolichotkeys" = {
      #     AppleSymbolicHotKeys = {
      #       # Disable 'Cmd + Space' for Spotlight Search
      #       "64" = {
      #         enabled = false;
      #       };
      #       # Disable 'Cmd + Alt + Space' for Finder search window
      #       "65" = {
      #         enabled = false;
      #       };
      #     };
      #   };
      # };

      # アプリ固有の設定（defaults write に相当）
      CustomUserPreferences = {
        # Rex: Option キーを Alt として送る（Settings > Terminal > Keyboard > Option key）。
        # 既定の Automatic は U.S. 配列でしか Alt にならず、ABC 配列では <M-a> が「å」になる
        "com.superlogical.rex" = {
          "Workspace.terminalOptionKeyBehavior" = "actsAsAlt";
        };
      };
    };

    keyboard = {
      enableKeyMapping = true; # キーマッピングを有効化
      remapCapsLockToControl = true; # CapsキーをControlに変更
    };

    # スクリーンセーバー設定
    # activationSettings = {
    #   askForPassword = true; # スクリーンセーバー後にパスワードを要求
    #   askForPasswordDelay = 5; # パスワード要求までの遅延（秒）
    # };
  };

  # システム全体の設定
  security = {
    # pam.enableSudoTouchIdAuth = true; # TouchIDでのsudo認証を有効化
    # tmux内のプロセスはGUIセッションから切り離されpam_tidが"UI not available"で失敗するため、GUIセッションへ再接続する
    pam.services.sudo_local.reattach = true; # tmux内でのsudoでもTouchID認証を有効化
    pam.services.sudo_local.touchIdAuth = true; # sudoでのTouchID認証を有効化
    pam.services.sudo_local.watchIdAuth = true; # sudoでのapple watchでの認証を有効化
  };


  # スクリーンセーバー関連の設定とアプリケーション固有の設定

  # システムコマンドを使用して設定する例
  system.activationScripts.postActivation.text = ''
    # Hammerspoon設定ファイルのパスを設定
    # TODO: ユーザーの環境に依存させたくないので修正したい
    # この部分ちゃんとわからないが~/.hammerspoonを削除する必要があるまたは手動でコマンドを打つ必要があるかもしれない
    defaults write org.hammerspoon.Hammerspoon MJConfigFile "/Users/happy/.config/hammerspoon/init.lua"
    echo "Hammerspoon configuration has been set to use /Users/happy/.config/hammerspoon/init.lua"

    # Arto（未公証アプリ）の quarantine 属性を削除
    xattr -dr com.apple.quarantine /Applications/Arto.app 2>/dev/null || true
    echo "Arto quarantine attribute removed"

  '';

  homebrew = {
    enable = true;
    onActivation = {
      cleanup = "uninstall";
    };
    taps = [
      # "homebrew/bundle"
      {
        name = "FelixKratz/formulae";
        trusted = true;
      }
      "manaflow-ai/cmux"
      {
        name = "tonisives/tap";
        trusted = true;
      }
      {
        name = "arto-app/tap";
        trusted = true;
      }
    ];
    brews = [
      "sqlite"
      "borders"
      "sketchybar"
      "gnupg"
      "coursier"
      "pngpaste"
      "luarocks"
    ];
    casks = [
      "alacritty"
      "alt-tab"
      "wezterm@nightly"
      "discord"
      "raycast"
      "slack"
      "google-chrome"
      "gyazo"
      "macskk"
      "scroll-reverser"
      "karabiner-elements"
      "vivaldi"
      "codex-app"
      "spotify"
      "jordanbaird-ice"
      "ghostty"
      "homerow"
      "ovim"
      "hammerspoon"
      "obsidian"
      "arto"
      "1password"
      "rex-app"
    ];
    masApps = {
      Kindle = 302584613;
      HazeOver = 430798174;
    };
  };

  fonts = {
    packages = with pkgs;[
      hackgen-font
      hackgen-nf-font
    ];
  };

  # 環境変数
  environment = {
    variables = {
      LANG = "ja_JP.UTF-8";
    };
  };

  # システムアプリケーション
  launchd.user.agents = {
    # 不要なサービスの無効化など
  };

  launchd.agents.my-startup-script = {
    script = ''
      #!/bin/bash
      # 辞書は存在しないときだけ生成する。
      # 毎回生成すると、稼働中の yaskkserv2 が読んでいる同一 inode を上書きしてしまう。
      if [ ! -f /tmp/dictionary.yaskkserv2 ]; then
        yaskkserv2_make_dictionary --dictionary-filename=/tmp/dictionary.yaskkserv2 /Users/happy/src/github.com/happy663/dotfiles/conf/.config/skk/dictionary/SKK-JISYO.L
      fi
      # --no-daemonize: daemonize するとスクリプトが即終了し、KeepAlive で再実行され続ける
      # --max-connections: 既定の16だと長寿命の nvim/denops が枠を使い切り、新規接続が即切断される
      # --config-filename: google-insert-katakana-only-candidate は設定ファイルでしか指定できない
      exec yaskkserv2 --no-daemonize --max-connections=256 --config-filename=${yaskkserv2Conf} --google-cache-filename=/tmp/yaskkserv2.cache /tmp/dictionary.yaskkserv2
    '';
    environment = {
      PATH = "/Users/happy/src/github.com/wachikun/yaskkserv2/target/release";
    };

    serviceConfig = {
      RunAtLoad = true;
      KeepAlive = true;
    };
  };

  launchd.agents.ice = {
    script = ''
      #!/bin/bash
      open -g -a Ice
    '';
    serviceConfig = {
      RunAtLoad = true;
      KeepAlive = false;
    };
  };

  launchd.agents.hammerspoon = {
    script = ''
      #!/bin/bash
      open -g -a Hammerspoon
    '';
    serviceConfig = {
      RunAtLoad = true;
      KeepAlive = false;
    };
  };

  launchd.agents.raycast = {
    script = ''
      #!/bin/bash
      open -g -a Raycast
    '';
    serviceConfig = {
      RunAtLoad = true;
      KeepAlive = false;
    };
  };
}
