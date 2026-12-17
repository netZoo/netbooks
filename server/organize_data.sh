#!/bin/bash
# Puts the notebook data in /opt/data in one folder per notebook:
#
#   /opt/data/netZooPy/<notebook>/  data of netbooks/netZooPy/<notebook>.ipynb
#   /opt/data/netZooR/<notebook>/   data of netbooks/netZooR/<notebook>.ipynb
#   /opt/data/shared/               files that several notebooks read; the folder
#                                   of each of those notebooks has a link to them
#   /opt/data/unused/               files that no notebook reads
#
# Run it on the server right after pulling the notebooks that use these paths:
#
#   sudo /home/ubuntu/netbooks/server/organize_data.sh --check  # list the changes
#   sudo /home/ubuntu/netbooks/server/organize_data.sh          # make them
#   sudo /home/ubuntu/netbooks/server/organize_data.sh --undo   # put everything back
#
# Each move is a rename on the same disk, so nothing is copied and no space
# is used. It checks the whole list first and changes nothing if a file is
# missing, if a new path is already taken, or if a user's notebook server is
# running (that user's notebooks still have the old paths). A second run
# changes nothing.
set -euo pipefail

DATA=/opt/data
MODE=${1:-}
case "$MODE" in
    ""|--check|--undo) ;;
    *) echo "usage: $0 [--check | --undo]" >&2; exit 2 ;;
esac
[ "$(id -u)" -eq 0 ] || { echo "Run it with sudo." >&2; exit 1; }
cd "$DATA"

# "move <path now> <new path>" and "link <shared file> <link>", relative to /opt/data
PLAN=$(cat <<'END_OF_PLAN'
# Folders that held one notebook's data, renamed after the notebook
move netZooPy/regPrior                                       netZooPy/Building_a_regulation_prior_network
move netZooPy/bonobo                                         netZooPy/bonobo_netbook
move netZooPy/ccle                                           netZooPy/ccle_analysis
move netZooPy/krcc                                           netZooPy/continuous_motif_priors_KRCC
move netZooPy/dragonnet                                      netZooPy/dragon_mirna
move netZooPy/coloncancer                                    netZooPy/drug_repurposing_colon_cancer
move netZooPy/dragon                                         netZooPy/netZoo_dragon_on_TFs_netbook
move netZooR/tissueeqtl                                      netZooR/condor-netbook
move egretnet                                                netZooR/egret_banovich_netbook
move netZooR/gbm                                             netZooR/gbm_pd1
move netZooR/geneex                                          netZooR/gene_expression_for_coexpression_nets
move tttutorial                                              netZooR/lioness_tcga_targeting_netbook
move netZooR/maizeenh                                        netZooR/maize_genome
move netZooR/colonObesity                                    netZooR/netZooR_tutorial_coloncancer
move netZooR/lungcancer                                      netZooR/sex_differences_LUAD
move netZooR/luadsexdiffen                                   netZooR/sex_differences_LUAD_EN
move netZooR/tcganets                                        netZooR/tcga_networks

# Files at the top of /opt/data, into the folder of the notebook that reads them
move Adrenal_Gland.csv                                       netZooPy/Controlling_The_Variance_Of_PANDA_Networks/Adrenal_Gland.csv
move cancer_colon_expression_tcga.txt                        netZooPy/Controlling_The_Variance_Of_PANDA_Networks/cancer_colon_expression_tcga.txt
move cancer_colon_motif.txt                                  netZooPy/Controlling_The_Variance_Of_PANDA_Networks/cancer_colon_motif.txt
move cancer_colon_ppi.txt                                    netZooPy/Controlling_The_Variance_Of_PANDA_Networks/cancer_colon_ppi.txt
move toynetwork.csv                                          netZooPy/condor_tutorial/toynetwork.csv
move esizef.csv                                              netZooPy/sambar_tutorial/esizef.csv
move genes.txt                                               netZooPy/sambar_tutorial/genes.txt
move mut.ucec.csv                                            netZooPy/sambar_tutorial/mut.ucec.csv
move Example_2comm.txt                                       netZooR/ALPACA/Example_2comm.txt
move GTEx_Analysis_2016-01-15_v7_RNASeQCv1.1.8_gene_tpm.gct  netZooR/ApplicationinGTExData/GTEx_Analysis_2016-01-15_v7_RNASeQCv1.1.8_gene_tpm.gct
move motif_GTEx.txt                                          netZooR/ApplicationinGTExData/motif_GTEx.txt
move pandaExprLCL.txt                                        netZooR/ApplicationinGTExData/pandaExprLCL.txt
move pandaExprWholeBlood.txt                                 netZooR/ApplicationinGTExData/pandaExprWholeBlood.txt
move ppi_GTEx.txt                                            netZooR/ApplicationinGTExData/ppi_GTEx.txt
move toy_eQTL.txt                                            netZooR/EGRET_toy_example/toy_eQTL.txt
move toy_expr.txt                                            netZooR/EGRET_toy_example/toy_expr.txt
move toy_genotype.vcf                                        netZooR/EGRET_toy_example/toy_genotype.vcf
move toy_map.txt                                             netZooR/EGRET_toy_example/toy_map.txt
move toy_motif_prior.txt                                     netZooR/EGRET_toy_example/toy_motif_prior.txt
move toy_ppi_prior.txt                                       netZooR/EGRET_toy_example/toy_ppi_prior.txt
move toy_qbic.txt                                            netZooR/EGRET_toy_example/toy_qbic.txt
move LUAD_PANDA.csv                                          netZooR/Finding_drugs_for_LUAD/LUAD_PANDA.csv
move Lung.csv                                                netZooR/Finding_drugs_for_LUAD/Lung.csv
move monsterCoexpLUAD.RData                                  netZooR/Finding_drugs_for_LUAD/monsterCoexpLUAD.RData
move ppi_complete.txt                                        netZooR/Finding_drugs_for_LUAD/ppi_complete.txt
move rse_gene_lung.Rdata                                     netZooR/Finding_drugs_for_LUAD/rse_gene_lung.Rdata
move tissues_motif.txt                                       netZooR/Finding_drugs_for_LUAD/tissues_motif.txt
move lclWB_indegreeDifference_otter.txt                      netZooR/TutorialOTTER/lclWB_indegreeDifference_otter.txt
move inDegree_allEdges_coloncancer.rdata                     netZooR/lioness_limma_tutorial_server/inDegree_allEdges_coloncancer.rdata
move lioness_coloncancer_subset.txt                          netZooR/lioness_limma_tutorial_server/lioness_coloncancer_subset.txt
move lclWB_indegreeDifference.rnk                            netZooR/panda_gtex_tutorial_server/lclWB_indegreeDifference.rnk

# Files that several notebooks read
move LCL_samples.txt                                         shared/LCL_samples.txt
move ToyExpressionData.txt                                   shared/ToyExpressionData.txt
move ToyMotifData.txt                                        shared/ToyMotifData.txt
move ToyPPIData.txt                                          shared/ToyPPIData.txt
move WholeBlood_samples.txt                                  shared/WholeBlood_samples.txt
move c2.cp.kegg.v7.0.symbols.gmt                             shared/c2.cp.kegg.v7.0.symbols.gmt
move expression_tpm_lcl_blood_subset.txt                     shared/expression_tpm_lcl_blood_subset.txt
move h.all.v6.1.symbols.gmt                                  shared/h.all.v6.1.symbols.gmt
move motif_subset.txt                                        shared/motif_subset.txt
move ppi_subset.txt                                          shared/ppi_subset.txt

# Files that no notebook reads
move DEresults_colonCancer.txt                               unused/DEresults_colonCancer.txt
move GSE1577.rdata                                           unused/GSE1577.rdata
move ToyExpressionDataLabels.txt                             unused/ToyExpressionDataLabels.txt
move ToyMiRList.txt                                          unused/ToyMiRList.txt
move ToyWeights.txt                                          unused/ToyWeights.txt
move biomart_annotation.txt                                  unused/biomart_annotation.txt
move biomart_annotation_expressionSetTutorial.txt            unused/biomart_annotation_expressionSetTutorial.txt
move chip.txt                                                unused/chip.txt
move clinicalData_colonCancer.txt                            unused/clinicalData_colonCancer.txt
move expr10.txt                                              unused/expr10.txt
move expr4.txt                                               unused/expr4.txt
move expression_colonCancer.txt                              unused/expression_colonCancer.txt
move gene_annotations.txt                                    unused/gene_annotations.txt
move gtex_cellLine_blood.rdata                               unused/gtex_cellLine_blood.rdata
move pandaExprWholeBlood.tx                                  unused/pandaExprWholeBlood.tx
move ppi.txt                                                 unused/ppi.txt
move sambar_gt.csv                                           unused/sambar_gt.csv

# Links in each notebook's folder to the shared files it reads
link shared/ToyExpressionData.txt                            netZooPy/Building_single-sample_regulatory_networks_using_LIONESS_and_netZooPy/ToyExpressionData.txt
link shared/ToyMotifData.txt                                 netZooPy/Building_single-sample_regulatory_networks_using_LIONESS_and_netZooPy/ToyMotifData.txt
link shared/ToyPPIData.txt                                   netZooPy/Building_single-sample_regulatory_networks_using_LIONESS_and_netZooPy/ToyPPIData.txt
link shared/ToyExpressionData.txt                            netZooPy/Up_and_running_with_PANDA_and_netZooPy/ToyExpressionData.txt
link shared/ToyMotifData.txt                                 netZooPy/Up_and_running_with_PANDA_and_netZooPy/ToyMotifData.txt
link shared/ToyPPIData.txt                                   netZooPy/Up_and_running_with_PANDA_and_netZooPy/ToyPPIData.txt
link shared/h.all.v6.1.symbols.gmt                           netZooPy/sambar_tutorial/h.all.v6.1.symbols.gmt
link shared/LCL_samples.txt                                  netZooR/ApplicationinGTExData/LCL_samples.txt
link shared/WholeBlood_samples.txt                           netZooR/ApplicationinGTExData/WholeBlood_samples.txt
link shared/h.all.v6.1.symbols.gmt                           netZooR/SAMBAR/h.all.v6.1.symbols.gmt
link shared/LCL_samples.txt                                  netZooR/TutorialOTTER/LCL_samples.txt
link shared/WholeBlood_samples.txt                           netZooR/TutorialOTTER/WholeBlood_samples.txt
link shared/c2.cp.kegg.v7.0.symbols.gmt                      netZooR/TutorialOTTER/c2.cp.kegg.v7.0.symbols.gmt
link shared/expression_tpm_lcl_blood_subset.txt              netZooR/TutorialOTTER/expression_tpm_lcl_blood_subset.txt
link shared/motif_subset.txt                                 netZooR/TutorialOTTER/motif_subset.txt
link shared/ppi_subset.txt                                   netZooR/TutorialOTTER/ppi_subset.txt
link shared/c2.cp.kegg.v7.0.symbols.gmt                      netZooR/lioness_limma_tutorial_server/c2.cp.kegg.v7.0.symbols.gmt
link shared/LCL_samples.txt                                  netZooR/panda_gtex_tutorial_server/LCL_samples.txt
link shared/WholeBlood_samples.txt                           netZooR/panda_gtex_tutorial_server/WholeBlood_samples.txt
link shared/c2.cp.kegg.v7.0.symbols.gmt                      netZooR/panda_gtex_tutorial_server/c2.cp.kegg.v7.0.symbols.gmt
link shared/expression_tpm_lcl_blood_subset.txt              netZooR/panda_gtex_tutorial_server/expression_tpm_lcl_blood_subset.txt
link shared/motif_subset.txt                                 netZooR/panda_gtex_tutorial_server/motif_subset.txt
link shared/ppi_subset.txt                                   netZooR/panda_gtex_tutorial_server/ppi_subset.txt
END_OF_PLAN
)

exists() { [ -e "$1" ] || [ -L "$1" ]; }
# what a link points to, relative to the link: netZooR/X/f.txt -> ../../shared/f.txt
target() { local up=${2//[!\/]/}; printf '%s%s' "${up//\//../}" "$1"; }

moves=()
links=()
while read -r op a b; do
    case "$op" in
        move) moves+=("$a $b") ;;
        link) links+=("$a $b") ;;
        ""|\#*) ;;
        *) echo "Bad line in the list: $op $a $b" >&2; exit 1 ;;
    esac
done <<< "$PLAN"

todo=()
problems=()
if [ "$MODE" != --undo ]; then
    for m in "${moves[@]}"; do
        set -- $m
        if exists "$1" && ! exists "$2"; then todo+=("move $1 $2")
        elif exists "$2" && ! exists "$1"; then :                       # moved already
        elif exists "$1"; then problems+=("both $1 and $2 exist")
        else problems+=("$1 is missing")
        fi
    done
    for l in "${links[@]}"; do
        set -- $l
        t=$(target "$1" "$2")
        if [ -L "$2" ] && [ "$(readlink "$2")" = "$t" ]; then :         # linked already
        elif exists "$2"; then problems+=("$2 exists and is not a link to $1")
        else todo+=("link $t $2")
        fi
    done
else
    for l in "${links[@]}"; do
        set -- $l
        t=$(target "$1" "$2")
        if [ -L "$2" ] && [ "$(readlink "$2")" = "$t" ]; then todo+=("unlink $2")
        elif exists "$2"; then problems+=("$2 is not a link to $1")
        fi
    done
    for (( i = ${#moves[@]} - 1; i >= 0; i-- )); do
        set -- ${moves[i]}
        if exists "$2" && ! exists "$1"; then todo+=("move $2 $1")
        elif exists "$1" && ! exists "$2"; then :                       # back already
        elif exists "$2"; then problems+=("both $1 and $2 exist")
        else problems+=("$2 is missing")
        fi
    done
fi

if [ ${#problems[@]} -gt 0 ]; then
    echo "Stopped without changing anything:" >&2
    printf '  %s\n' "${problems[@]}" >&2
    exit 1
fi
if [ ${#todo[@]} -eq 0 ]; then
    echo "Nothing to do."
    exit 0
fi
if [ "$MODE" = --check ]; then
    printf '%s\n' "${todo[@]}"
    echo "${#todo[@]} changes. Run it without --check to make them."
    exit 0
fi

running=$(systemctl list-units --type=service --state=running --no-legend --plain 'jupyter-*' 2>/dev/null | awk '{print $1}' || true)
if [ -n "$running" ]; then
    echo "Stopped without changing anything. These notebook servers are running:" >&2
    echo "$running" | sed 's/^/  /' >&2
    echo "Run it again once they have stopped (the idle culler stops each one within 2 hours)." >&2
    exit 1
fi

for t in "${todo[@]}"; do
    set -- $t
    case "$1" in
        move|link)
            d=$(dirname "$3")
            if [ ! -d "$d" ]; then install -d -m 755 "$d"; fi
            if [ "$1" = move ]; then mv -- "$2" "$3"; else ln -s -- "$2" "$3"; fi ;;
        unlink) rm -- "$2" ;;
    esac
    echo "$t"
done

if [ "$MODE" = --undo ]; then
    # remove the folders that the moves created and that are now empty
    for d in $(for m in "${moves[@]}" "${links[@]}"; do set -- $m; dirname "$2"; done | sort -u); do
        if [ "$d" != . ] && [ -d "$d" ] && [ -z "$(ls -A "$d")" ]; then
            rmdir "$d"
            echo "rmdir $d"
        fi
    done
fi
echo "Done: ${#todo[@]} changes."
