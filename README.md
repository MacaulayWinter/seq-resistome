# seq-resistome

[![Nextflow](https://img.shields.io/badge/version-%E2%89%A526.10.0-green?style=flat&logo=nextflow&logoColor=white&color=%230DC09D&link=https%3A%2F%2Fnextflow.io)](https://www.nextflow.io/)
[![CI](https://github.com/MacaulayWinter/seq-resistome/actions/workflows/ci.yml/badge.svg)](https://github.com/MacaulayWinter/seq-resistome/actions/workflows/ci.yml)

Antibiotic resistance genes (ARGs) in shotgun metagenomes: reads are
cleaned, host reads removed, and reads from ARGs counted against
[CARD](https://card.mcmaster.ca); each gene is then reported four ways (raw
reads, RPM, RPKM, copies per 16S rRNA gene copy) with every denominator
shown.

**Status:** v0.1. A release tag `v0.1.0` exists. The validation status is as
CLAUDE.md records it: V1 ran three pre-registered rounds and did not pass them
(D18; see Validation below), V2 failed marks 1, 2 and 3 (D32), V3 was not valid
evidence (D35), and V4 was pre-registered on a fresh draw (D35); CLAUDE.md does
not yet record V4's result. The counts are usable with the limitations listed. The plan and every decision are in
[CLAUDE.md](CLAUDE.md).

**RNA is not supported.** A sample declared as RNA (`molecule` = `rna`) is currently analysed as if it were DNA,
with no warning. Leave RNA samples out of your samplesheet until this is fixed.

It is the first domain pipeline after
[seq-triage](https://github.com/MacaulayWinter/seq-triage), and can take
seq-triage's results directly: only the samples seq-triage passed as
short-read metagenomes are analysed.

## Quick start

```bash
conda env create -f environment.yml && conda activate seq-resistome-dev
nextflow run MacaulayWinter/seq-resistome -profile test,docker --outdir results
```

Then open `results/resistome_summary.md`. On Apple Silicon use
`-profile test,docker,arm64`.

The first run downloads CARD (4 MB) into `~/.seq-resistome/card/`; with the
default human host removal it also downloads hostile's human index (about
4 GB) into `~/.seq-resistome/hostile/`. Both are reused by every later run.

## Usage

```bash
nextflow run MacaulayWinter/seq-resistome -profile docker \
    --input samplesheet.csv --outdir results
```

**Samplesheet** (CSV): `sample, fastq_1, fastq_2` (leave `fastq_2` empty for
single-end reads), then any columns of your own. Your columns (site, day,
treatment ...) are study metadata: carried through to the tables untouched,
never interpreted by v0.1. Several rows with the same sample name are one
sample in several files (lanes), joined in order.

```csv
sample,fastq_1,fastq_2,site,day
S1,S1_R1.fastq.gz,S1_R2.fastq.gz,river,1
S2,S2_R1.fastq.gz,S2_R2.fastq.gz,river,7
```

The pipeline stops, naming the problem, rather than guess: a column header
that looks like a pipeline column (`fastq2`, `R1`, `Sample`), a sample name
with spaces, lanes of one sample whose metadata disagree, or a metadata
column named like an output column.

**From seq-triage:** give seq-triage's results folder and the samplesheet
seq-triage was run with:

```bash
nextflow run MacaulayWinter/seq-resistome -profile docker \
    --input samplesheet.csv --triage_results seq_triage_results/ --outdir results
```

Samples seq-triage did not pass (verdict FAIL or UNCERTAIN), that are not
metagenomes, or are not short reads given as FASTQ are listed in
`samples_left_out.tsv` with the reason.

| Parameter | Default | What it does |
|---|---|---|
| `--card_version` | `validated` | `validated`: CARD 4.0.2, the CARD release this version pins (it pins the CARD version only; it does not say the pipeline passed validation). `latest`: the newest CARD release; every output then says it is not validated by the pipeline authors |
| `--card_cache` | `~/.seq-resistome/card` | Where CARD is kept between runs |
| `--host_index` | `human-t2t-hla` | hostile's human index (T2T-CHM13 plus HLA alleles) |
| `--host_fasta` | | Your own host genome instead (FASTA) |
| `--skip_host_removal` | `false` | For samples with no host (water, soil) |
| `--min_arg_reads`, `--min_breadth_ratio` | `2`, `0.5` | When a gene counts as detected (below) |

`nextflow run MacaulayWinter/seq-resistome --help` lists every parameter.

## Outputs

| File (in `--outdir`) | What it is |
|---|---|
| `resistome_summary.md` | **Start here.** Per sample: reads analysed, host share, 16S reads, ARGs detected; samples left out and why; how to read the numbers |
| `arg_long.tsv` | One row per sample and CARD gene with any mapped read: every measure, the detection call with its reason, `own_gene_label` (a label from CARD's wording, see Known limitations), the denominators and your metadata (the table later versions build on) |
| `arg_reads.tsv`, `arg_rpm.tsv`, `arg_rpkm.tsv`, `arg_copies_per_16s.tsv` | Gene x sample matrices of detected genes (a sample with none is a column of zeros) |
| `denominators.tsv` | Per sample: raw reads, reads after QC, host reads removed, reads analysed, mean read length, 16S reads, 16S bases and 16S copies |
| `samples_left_out.tsv` | Samples not analysed, and why |
| `fastp/`, `host_removal/`, `diamond/` (or `rgi/` with `--count_mode dna`), `16s/` | Each tool's own reports and per-gene read statistics (no reads are ever published) |
| `pipeline_info/` | Tool versions actually used (including the CARD release), run timeline and resource report |

Every table starts with two `#` lines naming the CARD release and the 16S
caveat below (`read.delim(..., comment.char = "#")` in R, `comment="#"` in
pandas).

## How the numbers are made

1. **fastp** trims adapters and low-quality bases (its defaults).
2. **hostile** removes host reads (human by default).
3. **DIAMOND blastx** translates each read and searches it against the
   proteins of CARD's *protein homolog models*: CARD's reference proteins
   for resistance genes (a detected gene is similar to a CARD reference;
   this does not show that it is acquired or that resistance is present) (`--count_mode protein`, the default). Comparing
   proteins, not DNA, means a gene from a species other than the one CARD's
   reference came from is still recognised: most of the DNA difference
   between species is synonymous and disappears on translation. Each read
   goes to its best-matching CARD protein, and counts only at 70% amino-acid
   identity or more (`--min_protein_read_identity`). With
   `--count_mode dna`, **RGI bwt** (with kma) maps reads to the DNA
   sequences of the same models instead, as in the first builds (rules in
   CLAUDE.md D19-D24). Resistance by point mutation (e.g. in *gyrA*) cannot
   be called from reads this way and is not reported.
4. **SortMeRNA** counts reads from 16S rRNA genes (SILVA bacteria and
   archaea).
5. The tables:
   - **reads**: reads assigned to the gene (each mate of a pair counts
     once) that pass the per-read identity, judged read by read (70%
     amino-acid identity in protein mode; 85% DNA identity in DNA mode,
     `--min_read_identity`); `reads_below_identity` counts the rest;
   - **RPM**: reads per million reads analysed (after QC and host removal);
   - **RPKM**: reads per kilobase of the CARD reference gene per million
     reads analysed;
   - **copies per 16S copy**: (gene bases covered by reads / gene length) /
     (16S copies), where 16S copies = the sum over 16S alignments of the
     bases each covers / the length of the SILVA reference it hit;
     alignments covering fewer than 50 bases, or matching their SILVA
     reference below 90% identity (`--min_16s_identity`: reads from 23S
     genes and other look-alikes), are not counted (`short_16s`,
     `low_identity_16s`). With
     `copies_per_16s_low95` and `copies_per_16s_high95`, a 95% interval for
     counting noise (the read count as Poisson, widened when a gene's reads
     clump). It does not cover bias from CARD's choice of reference
     sequence. Bacteria carry 1 to about 15
     copies of the 16S gene, so this is **not ARGs per cell or per genome**,
     and communities whose members carry more 16S copies look poorer in ARGs.
     A sample with no 16S reads gets NA, never zero or infinity.
   - **detected**: at least 2 reads, spread along the gene at least half as
     widely as reads landing at random would be. Reads piled on one stretch a
     gene shares with an unrelated gene do not count. In protein mode, the
     gene's kept reads together, weighted by alignment length, must match
     the CARD protein at 90% amino-acid identity or more
     (`--min_protein_gene_identity`; `read_identity`): a real gene from
     another species is typically 92-95% identical, a bacterium's own
     related gene 75-90%. Single reads cannot tell these apart (a related
     gene has conserved stretches), the whole gene can. In a mixture, other
     organisms' related genes put reads at 70-89% onto the same CARD protein
     and drag a real gene's pooled identity under 90%. So a gene that fails
     is still detected if its reads at 90% or more alone (at least 2, in
     `--min_protein_core_read_identity`) average 95% or more
     (`--min_protein_core_gene_identity`) and spread at least 0.8 times as
     widely as random reads (`--min_protein_core_breadth_ratio`); then only
     those reads are counted for the gene. `detected_by` says which rule
     called each gene (`f70g90`, `high_identity`, or `dna`). The route needs at least 4 such reads (`--min_protein_core_reads`).
     Set
     `--min_protein_core_gene_identity 0` to switch this off. A gene that fails
     only on gene identity, at 85% or more (`--min_protein_probable_gene_identity`,
     0 to switch off), is reported as `call = probable_homolog`: a related
     gene that may be the real one with a distant sequence; it is never counted
     as detected. Lengths and coverage
     are protein lengths times 3, so rpkm and copies are on the DNA scale.
     In DNA mode, only reads matching
     CARD's sequence at 85% identity or more count, each judged on its own
     (`--min_read_identity`, 0 to switch off): reads from a different gene
     that only resembles a CARD gene match it less well, and a few of them
     no longer hide a real gene. At least half a gene's reads must pass
     (`--min_identity_share`): a look-alike gene's reads that happen to match
     in a shared stretch are a minority. `read_identity` is the mean over the
     reads kept. Genes whose DNA is far (under ~85%) from CARD's sequence, as
     some porins are, are therefore not called in DNA mode even when present.
     Every hit is kept in `arg_long.tsv` with the reason it was or was not
     called.
   - **alleles**: one gene's reads can split between near-identical CARD
     sequences (alleles), leaving the minor ones too thin to be called and
     their reads uncounted. An undetected allele whose reads match it well
     has them counted under the detected gene of the same sample whose CARD
     sequence is at least 95% identical (`--min_protein_allele_identity` in
     protein mode, amino acids; `--min_allele_identity` in DNA mode; 0 to
     switch off). `merged_reads`, `merged_aligned_bases` and `merged_from`
     show what was added; `reads`, `rpm` and `rpkm` stay each gene's own,
     and no detection call changes.

## Validation

V1 tests detection, specificity and accuracy of copies per 16S copy on reads
simulated from complete *E. coli*, *Klebsiella* and *Enterobacter* genomes
mixed into real human gut and wastewater metagenomes, plus edge cases and the
CARD cache. Every round's marks were committed before its data was chosen
([round 1](validation/V1/PREREGISTRATION.md),
[round 2](validation/V1/PREREGISTRATION_round2.md),
[round 3](validation/V1/PREREGISTRATION_round3.md),
[round 4](validation/V1/PREREGISTRATION_round4.md)). **V1 has not passed.** Later rounds (V2 to V4) and their decisions are recorded in CLAUDE.md (D32-D35).

| Round | Detection (100% needed) | Specificity (0 unexplained) | Accuracy (all within 1.5x / 2x) | Edge cases | CARD cache |
|---|---|---|---|---|---|
| 1 | FAIL 526/544 | FAIL 23 families | FAIL 120/166 | PASS | PASS |
| 2 (16S fix) | FAIL 348/352 | FAIL 9 families | FAIL 70/89 | PASS | PASS |
| 3 (scored by location) | FAIL 543/544 | FAIL 22 of 2,337 genes | FAIL 354/358 | PASS | PASS |
| 4 (fixes D20-D24; truth from simulated depth) | FAIL 461/474 | FAIL 3 of 1,582 genes | FAIL 280/310 | PASS (E1-E3) | not run (setup error) |

Rounds 1 and 2 failed mostly because CARD names one gene in different ways
(CLAUDE.md D12, D15). Round 3's misses are real: reads from a bacterium's
own genes that only partly resemble a CARD gene (*E. coli* LptD, MdtK,
eptB) are called detected (D17). Round 4, on fresh genomes, missed
intrinsic genes of *Klebsiella* and *Enterobacter* that are 81-85%
DNA-identical to CARD's *E. coli* reference but 92-95% identical as
proteins (D25). That is why protein mode was built (D26, D27). **Protein
mode has not been validated:** its settings come from development on rounds
3 and 4. A pre-registered round on genera not yet seen, V2, failed marks 1, 2
and 3 (CLAUDE.md D32). The rules were then changed (D33-D35); V3, run on a
new draw, was not valid evidence because of an argument-order defect (D35),
and V4 was pre-registered on a fresh draw (D35).

## Known limitations (v0.1)

- Short reads only (Illumina, DNBSEQ, Element), as FASTQ.
- Counts are of reads, not organisms: which organisms carry the genes, and
  whether on plasmids, chromosomes or phages, is for later versions (roadmap
  in [CLAUDE.md](CLAUDE.md), D1 section 2).
- **Genes of a species' own genome, and genes found everywhere, can be
  called.** A detected gene means reads match CARD's reference closely: in
  protein mode 90% amino-acid identity or more, by either rule; in DNA mode a
  read counts at 85% DNA identity or more. The pipeline does not ask whether the gene is acquired.
  CARD's homolog models include some species' own genes. In the first real
  study (PRJEB44119, 60 human stool metagenomes) the *Bifidobacterium
  adolescentis* rpoB model was called in 57 of 60 samples, in 42 of them by
  the second rule (the gene's average identity over all kept reads was below
  90%), and MrmA (CARD's RlmN-like 23S rRNA methyltransferase of
  *Clostridioides difficile*, in CARD's Cfr-like 23S rRNA
  methyltransferase family) in 60 of 60 at a median 95% identity. Neither says the sample
  carries acquired resistance. The pipeline only labels and counts: the
  `own_gene_label` column of `arg_long.tsv` shows the CARD family or name
  text when it suggests a species' own gene (rpoB, ileS, murA models); the
  summary lists genes detected in nearly every sample (at least 95% of 20 or
  more samples, a convention; common acquired genes such as tet(W) appear
  too), genes called mostly by the second rule (not specific to any kind of
  gene), and how much of each sample's copies per 16S copy these genes
  carry. All of these are prompts to look, not verdicts, and change no
  count. A blank label does not mean the gene is acquired (MrmA is blank),
  and a label can be wrong (an acquired mupA is in the ileS family).
- Close alleles (TEM-1 vs TEM-116) cannot be told apart reliably from reads;
  judge at the level of CARD's AMR gene family.
- Found in validation (V1 rounds 1 and 2, CLAUDE.md D12, D15), stated before
  round 3: a gene can be called from 2 reads on a long CARD reference that
  only resembles a resistance gene (for example *E. coli* reads on a
  *Bifidobacterium* rpoB); ABC transporter genes are undercounted (about
  0.4x); chloramphenicol acetyltransferases and porins are overcounted (up
  to about 2x). These were found in DNA mode. About 1 in 8 genes RGI finds
  by protein similarity has DNA too far from CARD's reference for any read
  to map (vanG, rsmA, leuO in Enterobacterales, for example): DNA mode
  cannot see them, and protein mode may.
- CARD's own reference sequences only. CARD's variants collection
  (WildCARD), which might seem to help genes that differ from CARD's one
  reference, made every validation mark worse in development and is not
  used (CLAUDE.md D20; evidence in
  [validation/V1/outcomes_dev_round3_variants](validation/V1/outcomes_dev_round3_variants/README.md)).
  In DNA mode, genes only 80-90% identical to CARD's reference are
  therefore still partly counted; protein mode is meant to fix this.
- Protein mode (development, D26): porins with hypervariable loops (for
  example *Klebsiella* OmpK37) can fall below the 90% gene identity and be
  missed; a read on one part of a fused protein (for example
  ANT(3'')-II-AAC(6')-IId) can be counted to the fusion.
- No statistics yet: v0.1 counts and normalises. Comparisons between groups
  and times come in v0.2.

## Licences

The pipeline code is MIT-licensed. **CARD is not part of this repository**:
it is downloaded from card.mcmaster.ca on your machine. CARD is free for
non-commercial research use; use by a commercial organisation, even for
research, needs written permission from McMaster University
([CARD terms](https://card.mcmaster.ca/about)). The 16S references are
SILVA-derived databases distributed with SortMeRNA.

## Reproducibility

Every tool runs in a container (or conda environment) pinned to an exact
version; the launch environment is pinned in `environment.yml` with exact
lockfiles in `envs/`; nf-core modules are pinned by commit in
`modules.json`; CARD is pinned by version and checksum in
`assets/card_versions.csv`. `pipeline_info/software_versions.tsv` records
what actually ran.

## How this was built

With Claude Code (an AI coding assistant), working from a plan the author
agreed in advance. [CLAUDE.md](CLAUDE.md) is the public log: every decision,
its reason, and every CI fix.

## Citations

See [CITATIONS.md](CITATIONS.md).
