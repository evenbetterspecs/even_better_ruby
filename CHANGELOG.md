# Changelog

All notable changes to this project are documented in this file.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project follows [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- `even_better_ruby` CLI: reports only lines changed since `HEAD` by default, `--diff=BASE` for another base,
  `--all` for whole files.
- Cops: `QueryOutsideModel` (long chains are info), `PredicateOverLiteralComparison`, `StateWriteOutsideModel`, `EnumForStates`, `RestfulActions`,
  `ControllerNounName` (info), `ReachIntoData` (info), `GenericName` (info), `NamedRoute`, `GrowingLargeFile` (info),
  `LongParameterList`, `DuplicateDomainLiteral` (info, diff mode only), `MissingSpec` (diff mode only;
  skips a file whose methods are all private or protected).
- RuboCop's `Metrics/MethodLength` (info), `Metrics/CyclomaticComplexity` (info), `Metrics/AbcSize` (info) and
  `Metrics/PerceivedComplexity` (info), reported when a changed line falls inside the method.
