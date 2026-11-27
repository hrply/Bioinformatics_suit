# RBIO Container - Package Reference

## Environments

| Environment | Activate / Path | Python |
|---|---|---|
| Main (/opt/venv) | `. /opt/venv/bin/activate` | Python 3.12 |
| Pixi default | `/opt/scverse/.pixi/envs/default/bin/python` | Python 3.12 |
| Pixi pyucell | `/opt/scverse/.pixi/envs/pyucell/bin/python` | Python 3.12 |
| Pixi cellxgene | `/opt/scverse/.pixi/envs/cellxgene/bin/python` | Python 3.12 |
| Pixi scarf | `/opt/scverse/.pixi/envs/scarf/bin/python` | Python 3.12 |
| Pixi mowgli | `/opt/scverse/.pixi/envs/mowgli/bin/python` | Python 3.11 |
| Pixi sctriangulate | `/opt/scverse/.pixi/envs/sctriangulate/bin/python` | Python 3.12 |
| Pixi sopa | `/opt/scverse/.pixi/envs/sopa/bin/python` | Python 3.12 |
| Pixi pcdl | `/opt/scverse/.pixi/envs/pcdl/bin/python` | Python 3.12 |
| Pixi delnx | `/opt/scverse/.pixi/envs/delnx/bin/python` | Python 3.12 |
| scGPA (独立 workspace) | `/opt/scGPA/.pixi/envs/default/bin/python` | Python 3.12 |

---

## R Packages

(sorted A-Z, each with ≤20 word description of what it does)

| Package | Description |
|---|---|
| ALRA | Matrix imputation and completion for scRNA-seq data |
| AnnotationDbi | Database interface for annotation data mapping |
| AnnotationHub | Client for retrieving annotation resources from Bioconductor |
| AUCell | Identify cells with active gene sets using area-under-the-curve |
| BPCells | Ultra-fast single-cell RNA-seq matrix operations on disk |
| Batchelor | Batch correction methods for single-cell data |
| CATALYST | Analysis of cytometry data with mass cytometry tools |
| CellChat | Cell-cell communication analysis from scRNA-seq |
| ComplexHeatmap | Complex and customizable heatmap visualizations |
| ConsensusClusterPlus | Consensus clustering for subtype discovery |
| CytoGLMM | Differential analysis of cytometry data using GLMM |
| DESeq2 | Differential gene expression analysis with negative binomial models |
| enrichR | Gene set enrichment analysis via the Enrichr API |
| FlowSOM | Self-organizing map clustering for flow/mass cytometry |
| Giotto | Spatial transcriptomics analysis toolkit |
| GSVA | Gene set variation analysis for single-sample pathway scoring |
| MAST | Model-based analysis of single-cell transcriptomics |
| MERINGUE | Spatial gene expression pattern analysis |
| Nebulosa | Gene expression density visualization on UMAP/tSNE |
| Seurat | Comprehensive single-cell RNA-seq analysis toolkit |
| Signac | Single-cell ATAC-seq and chromatin accessibility analysis |
| SingleR | Automated cell type annotation using reference transcriptomes |
| SpatialCellChat | Spatially-resolved cell-cell communication analysis |
| batchelor | Batch correction methods for single-cell data (Bioconductor, same as Batchelor) |
| celltalker | Cell-cell communication from ligand-receptor interactions |
| circlize | Circular visualization for genomic data |
| clustree | Cluster resolution decision tree visualizations |
| diffcyt | Differential testing for high-dimensional cytometry data |
| flowCore | Core infrastructure for flow cytometry data handling |
| harmony | Fast batch correction using PCA-based integration |
| monocle | Single-cell trajectory and pseudotime analysis (legacy, BEAM algorithm) |
| monocle3 | Modern graph-based trajectory analysis for single cells (successor to monocle) |
| pagoda2 | Differential expression and hierarchical clustering for scRNA-seq |
| presto | Fast differential expression testing for Seurat objects |
| scDblFinder | Doublet detection for single-cell RNA-seq data |
| scater | Pre-processing, quality control and visualization for scRNA-seq |
| scde | Bayesian differential expression for single-cell data |
| scran | Normalization, clustering and differential expression for scRNA-seq |
| scTenifoldKnk | In-silico gene knockout on single-cell GRN with up/down direction prediction (v2.0) |
| scTenifoldNet | Construct and compare single-cell gene regulatory networks |
| slingshot | Lineage inference and pseudotime ordering of single cells |
| tradeSeq | Trajectory-based differential expression using GAMs |

---

## Python Packages (Main Environment /opt/venv)

(sorted A-Z, each with ≤20 word description)

| Package | Description |
|---|---|
| adjustText | Automatic text label placement to avoid overlaps in matplotlib |
| bbknn | Batch-balanced k-nearest neighbor graph for batch correction |
| biolord | Disentangled representation learning for single-cell biology |
| cell-blast | Cell type annotation via transcriptome reference mapping |
| cell2location | Spatial transcriptomics cell type deconvolution |
| cellbender | Remove background ambient RNA from scRNA-seq |
| cellcharter | Spatial clustering and analysis for spatial omics data |
| cellmapper | Cell type mapping and label transfer for single-cell data |
| cellphonedb | Cell-cell communication analysis from single-cell data |
| cellrank | Fate mapping and trajectory inference using RNA velocity |
| celldex | Reference datasets for cell type annotation |
| clone2vec | Clonal lineage embedding from VDJ sequencing data |
| decoupler | Gene regulatory network and pathway activity inference |
| diffxpy | Differential expression testing for single-cell data |
| dotools-py | Dropout gene expression recovery for scRNA-seq |
| doubletdetection | Doublet detection in scRNA-seq count matrices |
| episcanpy | Single-cell epigenomics analysis toolkit |
| favapy | Fiber analysis for visium spatial transcriptomics |
| FlowKit | Flow cytometry data analysis and visualization |
| grassp | Graph-based spatial pattern recognition for spatial omics |
| grnndata | Gene regulatory network data structure and utilities |
| gseapy | Gene set enrichment analysis in Python |
| gssnng | Gene set scoring for nearest neighbor graphs |
| harmonypy | Harmony batch correction algorithm Python port |
| infercnvpy | Infer copy number variation from single-cell RNA-seq |
| kompot | Differential abundance and expression analysis for multi-ome data |
| lazyslide | Lazy evaluation-based whole slide image analysis |
| moscot | Multi-omic single-cell optimal transport analysis |
| muon | Multi-modal single-cell data analysis framework |
| novae | Neural variational autoencoder for spatial transcriptomics |
| openTSNE | Fast t-SNE implementation with optimization improvements |
| palantir | Pseudotime trajectory inference using diffusion maps |
| panpipes | Multi-omic single-cell pipeline orchestration toolkit |
| partipy | Partition-based clustering for single-cell data |
| pertpy | Perturbation analysis toolkit for single-cell data |
| pybiomart | Python client for BioMart database queries |
| pychromvar | Chromatin variability analysis for scATAC-seq |
| pydeseq2 | Differential expression using DESeq2 method in Python |
| pyreadr | Read R data files (.rds, .rda) in Python |
| pytometry | Flow and mass cytometry data analysis in Python |
| pytximport | Import transcript-level quantification to gene-level counts |
| rectangle | Rectangular data embedding for single-cell analysis |
| scalex | Cross-species single-cell data integration using deep learning |
| sc-dandelion | BCR/TCR repertoire analysis for single-cell data |
| sc2spa | Map single-cell RNA-seq to spatial transcriptomics |
| sccellfie | Single-cell metabolic activity scoring |
| scfates | Fate mapping and lineage tree inference for single cells |
| scgen | Batch correction and perturbation prediction using VAE |
| scib | Benchmarking framework for single-cell integration methods |
| scirpy | BCR/TCR immune repertoire analysis for single-cell data |
| scvelo | RNA velocity estimation for single-cell RNA-seq |
| scvi-tools | Deep generative models for single-cell transcriptomics |
| scxpand | TCR repertoire expansion analysis |
| scyan | Cell type annotation using probabilistic models |
| sift-sc | Subcellular spatial imaging analysis toolkit |
| sincei | Single-cell epigenomics clustering and inference |
| snapatac2 | Single-cell ATAC-seq analysis toolkit |
| spatialproteomics | Spatial protein expression analysis toolkit |
| spatiomic | Spatial omics data analysis and visualization |
| squidpy | Spatial transcriptomics analysis and visualization |
| symphonypy | Reference-based cell type mapping using Harmony |
| tangram-sc | Deep learning spatial transcriptomics deconvolution |
| treedata | Tree data structure for hierarchical single-cell analysis |

---

## Python Packages (Pixi Environments)

All use solve-group for shared dependency versions. Path: `/opt/scverse/.pixi/envs/<env>/bin/python`

### default (zarr<3, pandas==2.2.2, graph-tool, CUDA 12.4)

| Package | Description |
|---|---|
| bengrn | Gene regulatory network benchmarking toolkit |
| cirrocumulus | Interactive visualization of large-scale single-cell data |
| DrugReflector | Compound ranking from gene expression signatures (ensemble NN, checkpoints at /opt/drugreflector/checkpoints) |
| dynamo-release | RNA velocity and vector field analysis for single cells |
| GenKI | Virtual gene knockout inference via variational graph autoencoder |
| gptbioinsightor | LLM-powered biological data interpretation |
| graph-tool | Efficient network analysis and graph algorithms (conda) |
| multivelo | Multi-omic RNA velocity integration |
| omicverse | Multi-omic single-cell analysis platform |
| pegasuspy | Demultiplexing, preprocessing and analysis of scRNA-seq |
| pyCrossTalkeR | Ligand-receptor interaction analysis for single-cell data |
| pySCENIC | Upstream TF activity screening via GRN inference (numpy2-patched 0.12.1) |
| schist | Stochastic block model clustering for single-cell data |
| vitessce | Interactive visualization of spatial omics data |

### pyucell (numpy<2)

| Package | Description |
|---|---|
| pyUCell | Single-cell gene signature scoring using UCell method |

### cellxgene (numpy==2.0.1)

| Package | Description |
|---|---|
| cellxgene | Interactive single-cell data visualization server |

### scarf (numpy==1.26.4)

| Package | Description |
|---|---|
| scarf | Scalable analysis of single-cell data with factor analysis |

### mowgli (Python 3.11, numpy<2, pytorch<2)

| Package | Description |
|---|---|
| mowgli | Single-cell integration and alignment using optimal transport |

### sctriangulate (squidpy==1.2.0, gseapy==0.10.4)

| Package | Description |
|---|---|
| scTriangulate | Multi-view clustering ensemble for single-cell analysis |

### sopa (anndata>=0.11.0)

| Package | Description |
|---|---|
| sopa | Spatial omics protein analysis and visualization |

### pcdl (spatialdata/zarr>=3)

| Package | Description |
|---|---|
| pcdl | PhysiCell digital biology data loader and visualizer |

### delnx (scipy<1.16)

| Package | Description |
|---|---|
| delnx | Neural network-based cell type classification for single cells |

### scgpa (独立 workspace `/opt/scGPA`; anndata 0.12, numpy 2.4)

TF→基因层面方向性补充。因 anndata>=0.12 / numpy 2.4 与 default env (anndata<0.11) 冲突而独立。
Python: `/opt/scGPA/.pixi/envs/default/bin/python`；核心模块 `PYTHONPATH=/opt/scGPA/repo/backend/virtualcell_service/app`。

| Package | Description |
|---|---|
| scGPA (dosedirko) | LLM-assisted directional virtual gene perturbation analysis from single-cell transcriptomes |

> **Usage:** `docker exec rbio /opt/scverse/.pixi/envs/<env>/bin/python script.py` or inside container: `/opt/scverse/.pixi/envs/<env>/bin/python script.py`
