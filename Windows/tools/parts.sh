#!/bin/bash
# Brings the models and the engine that come with the installer: bash parts.sh <Windows/build/parts>
#   languages  engine (npm, MPL 2.0) and models of Firefox Translations (MPL 2.0)
#   voice      DPDFNet (Apache 2.0)
set -euo pipefail
mkdir -p "$1/languages" "$1/voice"; cd "$1"
bring() { # place, address, sha256
  if ! echo "$3 *$1" | sha256sum -c --quiet 2> /dev/null; then curl -fsSL --retry 5 -o "$1" "$2"; echo "$3 *$1" | sha256sum -c --quiet; fi
}
bring languages/lex.50.50.plen.s2t.bin.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/pl-en/retrain_hr_HLLa6ZwsSomB0kyBr7Iz6w/exported/lex.50.50.plen.s2t.bin.gz 7ad8ce0f56b7537a82e7e522a48ea440395a909c547621934cf70daa1c543c36
bring languages/model.plen.intgemm.alphas.bin.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/pl-en/retrain_hr_HLLa6ZwsSomB0kyBr7Iz6w/exported/model.plen.intgemm.alphas.bin.gz 7f37aa5e065581c02fbd5fd4f3862a714944e223055edafe23095a68f3a49a76
bring languages/vocab.plen.spm.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/pl-en/retrain_hr_HLLa6ZwsSomB0kyBr7Iz6w/exported/vocab.plen.spm.gz 90f3d5a707eb8b221ab4139de6146e4741ab3196fbadf4562b03d727a0f8b822
bring languages/lex.50.50.ende.s2t.bin.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-de/retrain_hr_fix_names_SCgGhxUPQ2WAECHLRtzrMg/exported/lex.50.50.ende.s2t.bin.gz 0370d79cda6fed5dfa8f9b2a0009459bd2766893825bb5b8b5114169d18da6c4
bring languages/model.ende.intgemm.alphas.bin.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-de/retrain_hr_fix_names_SCgGhxUPQ2WAECHLRtzrMg/exported/model.ende.intgemm.alphas.bin.gz e3a74458faba3ab2752ed8355c5e3979f13395279c8fc1bd3f54a3c2316e4975
bring languages/vocab.ende.spm.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-de/retrain_hr_fix_names_SCgGhxUPQ2WAECHLRtzrMg/exported/vocab.ende.spm.gz 3b2ddbfac73f994f151a8994447d6b3d41ab0d3435da56f79c233f34d03e45c2
bring languages/lex.50.50.enes.s2t.bin.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-es/retrain_hr_fix_names_CUAEXUHoQum_cFqh-ZAryw/exported/lex.50.50.enes.s2t.bin.gz 37a067966f28ff0ba430fddb7412bc5b07afa2cd2fd5a46d9ad74045a1a06380
bring languages/model.enes.intgemm.alphas.bin.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-es/retrain_hr_fix_names_CUAEXUHoQum_cFqh-ZAryw/exported/model.enes.intgemm.alphas.bin.gz fe4025fde24a4d5f80533cfb7acd53d0eb7f194dfc2d8f427f0d4563cfb6ac06
bring languages/vocab.enes.spm.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-es/retrain_hr_fix_names_CUAEXUHoQum_cFqh-ZAryw/exported/vocab.enes.spm.gz ae2760c04bc6eb5362b16e5c2f145c376bb04bac421c33ba3c0766805e6f03b3
bring languages/lex.50.50.enfr.s2t.bin.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-fr/retrain_hr_NLIxDbE1TBGyOTI-zwZagw/exported/lex.50.50.enfr.s2t.bin.gz 055987f0b585b61c4914fb4469e2392fda0b25d3f7784275974f920e7b631997
bring languages/model.enfr.intgemm.alphas.bin.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-fr/retrain_hr_NLIxDbE1TBGyOTI-zwZagw/exported/model.enfr.intgemm.alphas.bin.gz 22cdaf3dc9a1da6e5818b5576737182467f3cd97e6fd6f94e4273eb7b56d1e3f
bring languages/vocab.enfr.spm.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-fr/retrain_hr_NLIxDbE1TBGyOTI-zwZagw/exported/vocab.enfr.spm.gz 5dcadaad8191fb4eb7677bce07098a20221dec95976a4db796f3a17cc82b4541
bring languages/lex.50.50.enit.s2t.bin.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-it/retrain_hr_fix_names_GPSr_u8PSmC9fOx1ZDCHoA/exported/lex.50.50.enit.s2t.bin.gz cd7ef06c0b872c15286a9796f105eb62693f14665490546ac70ce1c6c8f16d47
bring languages/model.enit.intgemm.alphas.bin.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-it/retrain_hr_fix_names_GPSr_u8PSmC9fOx1ZDCHoA/exported/model.enit.intgemm.alphas.bin.gz cfff470e9f29e27132723589a8bc985648f92773410e5f6fc43293d9e19f97f1
bring languages/vocab.enit.spm.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-it/retrain_hr_fix_names_GPSr_u8PSmC9fOx1ZDCHoA/exported/vocab.enit.spm.gz 8f99a6f493bf7e1a03fbba19928d7dc7bf9a1b7938238467f3e80a58c0d50485
bring languages/lex.50.50.enuk.s2t.bin.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-uk/docmt-vocab_a2OVwdI-Sg-SBZ_0Joqb0w/exported/lex.50.50.enuk.s2t.bin.gz 0c368488f43c5165c341b5112a02e42a1fabcc7bd0103d56262da025a9b3196f
bring languages/model.enuk.intgemm.alphas.bin.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-uk/docmt-vocab_a2OVwdI-Sg-SBZ_0Joqb0w/exported/model.enuk.intgemm.alphas.bin.gz a832a434ce97764c285dd9f7c193d0c283b80a61bf93fbafdcb8a6bd02273e12
bring languages/vocab.enuk.spm.gz https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/models/en-uk/docmt-vocab_a2OVwdI-Sg-SBZ_0Joqb0w/exported/vocab.enuk.spm.gz 3e8e291d2c09f9ef98bace26e8092269807bbdad69f367d9a11b5c7c2cc009bb
bring voice/dpdfnet2_48khz_hr.onnx https://github.com/k2-fsa/sherpa-onnx/releases/download/speech-enhancement-models/dpdfnet2_48khz_hr.onnx 0b399f8a58dc4d70d8cd97541f5c39869406145193b957d00a03b66070944928
bring bergamot.tgz https://registry.npmjs.org/@browsermt/bergamot-translator/-/bergamot-translator-0.4.9.tgz 9011be93222d839d7448ffdf00549d53ce8f541fd782ffc79779d1756397c41f
tar -xzf bergamot.tgz -C languages --strip-components 2 package/worker
echo '{ "type": "commonjs" }' > languages/package.json
