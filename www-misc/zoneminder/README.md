# www-misc/zoneminder

ZoneMinder for Gentoo: the 1.38 release, live release branches, dated master
snapshots, and 1.36.

## USE flags (1.38 and later)

| Flag | What it does |
| --- | --- |
| `apiv2-cake` (default) | API v2 at `/zm/api` from upstream's CakePHP 2 API |
| `apiv2-php` | API v2 from [zm-php-api](https://github.com/nabbi/zm-php-api), a CakePHP-free drop-in |
| `apiv3` | Adds [`www-misc/zm-api`](../zm-api/README.md), the Rust API v3, next to API v2 |
| `audiomotion` (default) | Installs [audioMotion-analyzer](https://github.com/hvianna/audioMotion-analyzer) (AGPL-3+, not shipped by upstream) for the audio visualization on the Watch, Montage and Event pages. Master only |
| `apache2` (default) / `nginx` | Web server |
| `go2rtc` | Pulls in [`media-video/go2rtc`](../../media-video/go2rtc) for WebRTC and MSE live view (`ZM_GO2RTC_PATH`, Go2RTC on each monitor). go2rtc's shipped config is locked down as upstream [PR #9123](https://github.com/ZoneMinder/zoneminder/pull/9123) documents; its `docs/installationguide/go2rtc.rst` has the web server setup that puts ZoneMinder's login in front of go2rtc (the readthedocs guide predates it). Master only |
| `mariadb` | MariaDB Connector/C and DBD::MariaDB (master only) |
| `neolink` | `neolink://` Source Paths for Baichuan-only Reolink cameras: pulls in [`media-video/neolink`](../../media-video/neolink), which master runs per monitor since upstream 11bab2166. Master only |
| `v4l` | Local (USB, analog) cameras go through libv4l2, for formats ZoneMinder can't decode, such as old gspca webcams. Master only |

Set exactly one of `apiv2-cake` and `apiv2-php`. 1.36 has none of these flags.

## Install

As root:

```shell
emerge --noreplace app-eselect/eselect-repository dev-vcs/git
eselect repository enable oubliette && emaint sync -r oubliette
mkdir -p /etc/portage/package.{accept_keywords,use,mask}
echo 'www-misc/zoneminder::oubliette ~amd64' > /etc/portage/package.accept_keywords/zoneminder
echo 'media-video/ffmpeg x264 x265 jpeg2k' > /etc/portage/package.use/zoneminder-ffmpeg

# optional
#echo 'www-misc/zoneminder apiv2-php -apiv2-cake' >> /etc/portage/package.use/zoneminder
#echo 'www-misc/zoneminder apiv3'                 >> /etc/portage/package.use/zoneminder

emerge -av www-misc/zoneminder
```

Then follow `/usr/share/doc/zoneminder-*/README.gentoo*`. For `apiv3`, see
[www-misc/zm-api](../zm-api/README.md).

### Stable (`amd64`) hosts

Keyword the Perl dependencies and build PHP with what ZoneMinder needs:

```shell
printf '%s\n' dev-perl/Class-Std dev-perl/Class-Std-Fast dev-perl/HTTP-Lite \
  dev-perl/IO-Socket-Multicast dev-perl/SOAP-WSDL dev-perl/Sys-Mmap \
  dev-perl/URI-Encode dev-perl/X10 > /etc/portage/package.accept_keywords/zoneminder-deps
# with USE=nginx, use fpm instead of apache2 on both lines
cat > /etc/portage/package.use/zoneminder-php <<'END'
dev-lang/php apache2 curl gd inifile intl mysql mysqli pdo sockets sysvipc unicode
app-eselect/eselect-php apache2
END
```

For 1.36, also keyword `dev-perl/Data-Entropy` and `dev-perl/Data-Float`.

## Choosing a series

Write the line for your series to `/etc/portage/package.accept_keywords/zoneminder`.
The 1.36 series also need `>=www-misc/zoneminder-1.37` in
`/etc/portage/package.mask/zoneminder`. Master snapshots also need these lines
there, so that the newest snapshot wins over the live ebuilds in any master series:

```text
~www-misc/zoneminder-9999::oubliette
~www-misc/zoneminder-1.38.9999::oubliette
~www-misc/zoneminder-1.36.9999::oubliette
```

Remove that file for any other series.

| Series | Line |
| --- | --- |
| 1.38 release (default) | `www-misc/zoneminder::oubliette ~amd64` |
| 1.38 live | `=www-misc/zoneminder-1.38.9999::oubliette **` |
| master snapshots | `www-misc/zoneminder::oubliette **` |
| master live | `=www-misc/zoneminder-9999::oubliette **` |
| 1.36 release | `=www-misc/zoneminder-1.36*::oubliette ~amd64` |
| 1.36 live | `=www-misc/zoneminder-1.36.9999::oubliette **` |

Live ebuilds build the branch head on every rebuild. A snapshot pins one master
commit (`1.39.65_pre20261231`). To hold a host at a snapshot, name it in full:
`~www-misc/zoneminder-1.39.65_pre20261231::oubliette **`.

Database migrations only go forward. Back up the database before moving to a
newer series; going back means restoring that backup.

## Maintaining

- **Snapshots:** `scripts/snapshot.sh zoneminder [date|commit]` copies the 9999
  ebuild, pins the commit and submodules, and refreshes the Manifest. Keep the
  last two or three.
- **Pending patches:** `files/master-security` holds our fixes that are open
  upstream, applied by the master ebuilds only. Rebuild the set with
  `scripts/security-patches.sh` after each snapshot; a fix that has merged
  stops the script until it is off the list. As of 2026-12-31 it carries
  these upstream PRs:
  - #9367: an unknown user's password is checked against a dummy hash
  - #9369: the fail2ban filter matches failed logins again
  - #9373: the modern skin's console and workspace open with a camera that is
    neither analysed nor decoded
  - #9375: events can be exported from the modern skin
  - #9377: names, options and URLs printed into scripts are encoded
  - #9379: the modern watch page sends the stop of a released zoom, focus or
    iris button

  #9371 (login throttle) is left out until it merges: it adds a database update
  under a version number upstream has not given it yet. `1.39.64_pre20261229`
  predates the modern skin and skips #9373, #9375 and #9379.
- **zm-php-api pin:** bump `ZM_PHP_API_PV` in 9999, the release ebuild and the
  snapshots. Then regenerate the Manifest, revision-bump, and copy 9999 over
  1.38.9999 (they are the same file).
- **Checks:** `pkgcheck scan --checks=-RedundantVersionCheck --keywords=-PotentialStable`.
  `scripts/sandbox-test.sh` runs fetch, unpack and prepare on a private
  config root without root. It compiles nothing.

This README is in the Manifest. After editing it, run
`ebuild zoneminder-9999.ebuild manifest`.
