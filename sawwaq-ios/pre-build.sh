#!/usr/bin/env bash
# ينسخ اللعبة الجاهزة وموسيقاها داخل الحزمة
set -e
rm -rf Resources/web && mkdir -p Resources/web && cp -r web/. Resources/web/
