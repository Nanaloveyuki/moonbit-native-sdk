#!/bin/sh
compiler=$1
shift
exec "$compiler" -fPIC "$@"
