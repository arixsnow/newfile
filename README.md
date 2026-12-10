# newfile

Create files with a given mode, owner, size and content.

A file appears under its name only once its content, owner and mode are set,
and a file that fails at any step does not appear. An existing file is replaced
only with `-f`, by `rename(2)`. See `newfile(1)` for the full description.

## Examples

Create an executable script:

```sh
newfile -m 0755 script.sh
```

Create a private key owned by `www-data`, with any missing parent directories:

```sh
newfile -p -m 0600 -o www-data:www-data /var/www/secrets/app.key
```

Replace a file and keep a numbered backup of the old one:

```sh
newfile -f --backup=numbered -m 0644 config.txt
```

`newfile --help` lists every option.

## Installing

Ubuntu, from the [PPA](https://launchpad.net/~arixsnow/+archive/ubuntu/newfile):

```sh
sudo add-apt-repository ppa:arixsnow/newfile
sudo apt install newfile
```

Fedora, from [Copr](https://copr.fedorainfracloud.org/coprs/arixsnow/newfile/):

```sh
sudo dnf copr enable arixsnow/newfile
sudo dnf install newfile
```

Packages are built for x86_64 on Ubuntu 26.04 and 26.10 and on Fedora 44, 45
and rawhide. On other Linux distributions, build from source.

## Building

Building needs Linux, a C99 compiler and a POSIX `make`.

```sh
make
make check
make install
```

`make` builds into `build/`, or into `BUILDDIR` if set. `make check` runs the
test suite. `make dist` writes a `.tar.xz` of the source.

`make install` installs under `/usr/local`. Set `PREFIX` to change it, and
`DESTDIR` to stage into a package root:

```sh
make install PREFIX=/usr DESTDIR=/tmp/pkg
```

`CC`, `CFLAGS`, `CPPFLAGS` and `LDFLAGS` are read from the environment or the
command line. A `CFLAGS` or `LDFLAGS` value replaces the default flags.
`WERROR=-Werror` turns warnings into errors, as the checks do.

The checks also run in containers. The host needs podman and `/dev/fuse`, and
`/dev/kvm` for the filesystem checks:

```sh
sh tests/ci/run.sh dev all
sh tests/ci/run.sh release all
```

`dev` runs every development check on Fedora 45. `release` builds and tests
newfile on each distribution it is packaged for, with that distribution's
package build flags.

## Documentation

`man newfile` after installing, or `man -l doc/newfile.1` in the source tree.

## Reporting bugs

<https://github.com/arixsnow/newfile/issues>

## License

BSD 3-Clause. See [LICENSE](LICENSE). `make install` installs a copy in
`$PREFIX/share/licenses/newfile/`.
