#!/usr/bin/env bash
slugify() {
  printf '%s' "$1" | tr 'A-Z ' 'a-z-'
}
