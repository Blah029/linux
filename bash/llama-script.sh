#!/usr/bin/env bash


usage() {
    cat << EOF
Start llama.cpp server
Usage: $(basename "${BASH_SOURCE[0]}") [options] parameter

Options:
    -h, --help                  Print help and exit
    --llama-help                Print llama.cpp help and exit
    -v, --verbose               Enable verbose output
    -a, --all                   Run all supporting tools
    -s, --source <repository>   Binary source. Default github
                                    github-vulkan       - Run downloaded GitHub Vulkan release
                                    github-rocm         - Run downloaded GitHub ROCm release
                                    huggingface         - Run HugginFace realease installed from llama.app
    -m, --model <model>         Large language model. Default qwen4-35b-unsloth
                                    gemma-4-26b         - Gemma 4 26B A4B
                                    qwen3.8-27b-swift   - ukisai Swift 1.5 Qwen3.8 27B GSQ RCO IQ3_S
                                    qwen3.8-27b-unsloth - unsloth Qwen3.8 27B UD IQ4_XS
                                    qwen4-35b-gsqrco    - ista-daslab Qwen4 35B-A3B GSQ-RCO IQ3_S
                                    qwen4-35b-unsloth   - unsloth Qwen4 35B-A3B UD IQ3_S
                                    inkling-2-swift     - ukisai Swift Inkling 2 Mini IQ4_XS
                                    inkling-2-unsloth   - unsloth Inkling 2 Mini UD IQ4_XS
    --dense-tesnsor <gguf path> Print tensor override argument for dense models
                                    ~/applications/llama-cpp/models/<gguf path>
    --moe-tesnsor <gguf path>   Print tensor override argument for moe models
                                    ~/applications/llama-cpp/models/<gguf path>
EOF
    exit
}


die() {
    echo >&2 -e "${1-}\n"
    usage
    exit
}


parse_arguments() {
    # Defaults
    llama_help_flag=false
    verbose_flag=false
    tools_flag=false
    command_source="huggingface"
    model="qwen4-35b-unsloth"
    ctxpact_model="${model}"
    tensor_type=false
    
    # Parse flags and named parameters
    while :; do
        case "${1-}" in
            -h | --help) usage;;
            --llama-help) llama_help_flag=true;;
            -v | --verbose) verbose_flag=true;;
            -a | --all) tools_flag=true;;
            -s | --source)
                command_source="${2-}"
                shift
                ;;
            -m | --model)
                model="${2-}"
                ctxpact_model="${model}"
                shift
                ;;
            --dense-tensor)
                model="${2-}"
                tensor_type="dense"
                shift
                ;;
            --moe-tensor)
                model="${2-}"
                tensor_type="moe"
                shift
                ;;
            # Exit if an unexpected option is passed
            -?*) die "Unexpected option: $1";;
            # If no matches, break while loop to parse positional parameters
            *) break;;
        esac
        shift
    done
    
    # Parse positional parameters
    args=("$@")

    # Check for required named parameters
    [[ -z "${command_source-}" ]] && die "Missing required parameter: --source"
    [[ -z "${model-}" ]] && die "Missing required parameter: --model"
}


kill_processes(){
    # Text generation
    pkill llama
    pkill qdrant
    pkill -f ctxpact
    # Image generation
    pkill -f sd-server
    sleep 1
}


print_layers() {
    if [[ $tensor_type == "dense" ]]; then
        python_code="
import sys, re, collections, gguf
b = collections.Counter()
for t in gguf.GGUFReader(sys.argv[1]).tensors:
    m = re.match(r'blk\.(\d+)\.ffn_',t.name)
    if m:
        b[int(m[1])]+=int(t.n_bytes)
        print(t.name)
print('blk\\\\.(%s)\\\\.ffn_.*=CPU' % '|'.join(str(k) for k, _ in b.most_common()))
print('Skip layer %s if GGUF includes MTP' % max(b))"
    elif [[ $tensor_type == "moe" ]]; then
        python_code="
import sys, re, collections, gguf
b = collections.Counter()
for t in gguf.GGUFReader(sys.argv[1]).tensors:
    m = re.match(r'blk\.(\d+)\.ffn_.*_exps.weight',t.name)
    if m:
        b[int(m[1])]+=int(t.n_bytes)
        print(t.name)
print('blk\\\\.(%s)\\\\.ffn_.*_exps.weight=CPU' % '|'.join(str(k) for k, _ in b.most_common()))
print('Skip layer %s if GGUF includes MTP' % max(b))"
    fi
    source $HOME/.venvs/gguf/bin/activate && python3 -c "${python_code}" \
        "$HOME/applications/llama-cpp/models/${model}" && deactivate
}


tools() {
    # Context compaction proxy
    nohup ptyxis -- bash -c "cd $HOME/Documents/github/ctxpact \
        && source .venv/bin/activate \
        && python -m ctxpact.server --config config-${ctxpact_model}.yaml" > /dev/null 2>&1 &
    # Embedding model
    nohup ptyxis -- bash -c "${command} \
        -a nomic-embed-text-v1 \
        -m $HOME/applications/llama-cpp/models/nomic/nomic-embed-text-v1.f16.gguf \
        --rope-scaling yarn \
        --rope-freq-scale .75 \
        -c 2048 \
        -b 2048 \
        -ub 2048 \
        -ngl all \
        --embedding \
        --host 0.0.0.0 \
        --port 8081" > /dev/null 2>&1 &
    # Vector database
    nohup ptyxis -- bash -c "cd $HOME/applications/qdrant \
        && ./qdrant" > /dev/null 2>&1 &
}


autoload() {
    # Command
    case ${command_source} in
        "github-vulkan") command="$HOME/applications/llama-cpp/binary/vulkan/llama-server";;
        "github-rocm") command="$HOME/applications/llama-cpp/binary/rocm/llama-server";;
        "huggingface") command="llama serve-child";;
    esac

    # Model
    model_dir="$HOME/applications/llama-cpp/models"
    gemma_args=(
        -c 131027
        -ncmoe 7
        -ctk q8_0
        -ctv q8_0
        --temp 1.0
        --top-k 64
        --top-p 0.95
    )
    qwen_args=(
        -ctk q5_0
        -ctv q5_0
        -lm none
        -ctkd q5_0
        -ctvd q5_0
        --temp 1.0
        --top-k 20
        --top-p 0.95
        --min-p 0.0
        --presence-penalty 0.0
        --repeat-penalty 1.0
        --spec-draft-n-max 2
        --reasoning-preserve
    )
    inkling_args=(
        -ctk q8_0
        -ctv q8_0
        -lm none
        -ctkd q8_0
        -ctvd q8_0
        --temp 1.0
        --min-p 0.0
        --spec-draft-n-max 2
    )
    case "${model}" in
        "gemma-4-26b") command_args+=(
            ${gemma_args[@]}
            -a "gemma-4-26B-A4B-it-qat-UD-Q4_K_XL"
            -m "${model_dir}/gemma/unsloth/gemma-4-26B-A4B-it-qat-UD-Q4_K_XL.gguf"
            -md "${model_dir}/gemma/unsloth/mtp-gemma-4-26B-A4B-it-qat-Q8_0.gguf"
            -mm "${model_dir}/gemma/unsloth/mmproj-gemma-4-26B-A4B-it-qat-F16.gguf"
            --spec-type "draft-mtp"
        );;  
        "qwen3.8-27b-swift") command_args+=(
            ${qwen_args[@]}
            -a "Swift-1.5-Qwen3.8-27B-GSQ-RCO-IQ3_S"
            -m "${model_dir}/qwen3.8/ukisai/Swift-1.5-Qwen3.8-27B-GSQ-RCO-IQ3_S-mtp.gguf"
            -mm "${model_dir}/qwen3.8/unsloth/mmproj-Qwen3.8-27B-BF16.gguf"
            --spec-type "draft-mtp"
            -c 196608
            -ot "blk\.(37|58)\.ffn_.*=CPU"
        );;
        "qwen3.8-27b-unsloth") command_args+=(
            ${qwen_args[@]}
            -a "Qwen3.8-27B-UD-IQ4_XS"
            -m "${model_dir}/qwen3.8/unsloth/Qwen3.8-27B-UD-IQ4_XS.gguf"
            -mm "${model_dir}/qwen3.8/unsloth/mmproj-Qwen3.8-27B-BF16.gguf"
            --spec-type "draft-mtp"
            -c 147456
            -ot "blk\.(58|59|63|60|55)\.ffn_.*=CPU"
        );;
        "qwen3.8-27b-unsloth-2")
            command_args+=(
                ${qwen_args[@]}
                -a "Qwen3.8-27B-UD-IQ4_XS"
                -m "${model_dir}/qwen3.8/unsloth/Qwen3.8-27B-UD-IQ4_XS.gguf"
                -mm "${model_dir}/qwen3.8/unsloth/mmproj-Qwen3.8-27B-BF16.gguf"
                --spec-type "draft-mtp"
                -c 262144
                -ot "blk\.(58|59|63|60|55|56)\.ffn_.*=CPU"
            )
            ctxpact_model="qwen3.8-27b-unsloth"
            ;;
        "qwen4-35b-gsqrco") command_args+=(
            ${qwen_args[@]}
            -a "Qwen4-35B-A3B-GSQ-RCO-IQ3_S"
            -m "${model_dir}/qwen4/ista-daslab/Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00001-of-00002.gguf"
            --ple "${model_dir}/qwen4/unsloth/Qwen4-35B-A3B-engram-Q8_0.gguf_file"
            -mm "${model_dir}/qwen4/unsloth/mmproj-Qwen4-35B-A3B-BF16.gguf"
            --spec-type "draft-mtp"
            -c 196608
            -lzm on
            -ot per_layer_token_embd=CPU
            -ot "blk\.(5|6|7|10|14|16|17|19|20|21|23)\.ffn_.*_exps.weight=CPU"
        );;
        "qwen4-35b-unsloth") command_args+=(
            ${qwen_args[@]}
            -a "Qwen4-35B-A3B-UD-IQ3_S"
            -m "${model_dir}/qwen4/unsloth/Qwen4-35B-A3B-UD-IQ3_S-00001-of-00002.gguf"
            --ple "${model_dir}/qwen4/unsloth/Qwen4-35B-A3B-engram-Q8_0.gguf_file"
            -mm "${model_dir}/qwen4/unsloth/mmproj-Qwen4-35B-A3B-BF16.gguf"
            --spec-type "draft-mtp"
            -c 131027
            -lzm on
            -ot per_layer_token_embd=CPU
            -ot "blk\.(16|17|18|19|20|21|22|23|24|25|26)\.ffn_.*_exps.weight=CPU"
        );;
        "qwen4-35b-unsloth-2")
            command_args+=(
                ${qwen_args[@]}
                -a "Qwen4-35B-A3B-UD-IQ3_S"
                -m "${model_dir}/qwen4/unsloth/Qwen4-35B-A3B-UD-IQ3_S-00001-of-00002.gguf"
                --ple "${model_dir}/qwen4/unsloth/Qwen4-35B-A3B-engram-Q8_0.gguf_file"
                -mm "${model_dir}/qwen4/unsloth/mmproj-Qwen4-35B-A3B-BF16.gguf"
                --spec-type "draft-mtp"
                -c 212992
                -lzm on
                -ot per_layer_token_embd=CPU
                -ot "blk\.(16|17|18|19|20|21|22|23|24|25|26|27|28|29)\.ffn_.*_exps.weight=CPU"
            )
            ctxpact_model="qwen4-35b-unsloth"
            ;;
        "inkling-2-swift") command_args+=(
            ${qwen_args[@]}
            -a "Swift-Inkling-2-Mini-IQ4_XS"
            -m "${model_dir}/inkling-2/ukisai/Swift-Inkling-2-Mini-IQ4_XS.gguf"
            -md "${model_dir}/inkling-2/unsloth/dspark-Inkling-2-Mini-Q8_0.gguf"
            -mm "${model_dir}/inkling-2/unsloth/mmproj-Inkling-2-Mini-BF16.gguf"
            --spec-type "draft-dspark"
            -c 147456
            -ot "blk\.(0|1|2|3)\.ffn_.*_exps.weight=CPU"
            --top-k 20
            --top-p 0.95
        );;
        "inkling-2-unsloth") command_args+=(
            ${qwen_args[@]}
            -a "Inkling-2-Mini-UD-IQ4_XS"
            -m "${model_dir}/inkling-2/unsloth/Inkling-2-Mini-UD-IQ4_XS.gguf"
            -md "${model_dir}/inkling-2/unsloth/dspark-Inkling-2-Mini-Q8_0.gguf"
            -mm "${model_dir}/inkling-2/unsloth/mmproj-Inkling-2-Mini-BF16.gguf"
            --spec-type "draft-dspark"
            -c 131027
            -ot "blk\.(20|21|22|0|1|2|3)\.ffn_.*_exps.weight=CPU"
            --top-k 0
            --top-p 1.0
        );;
        *) die "Incorrect model name: ${model}";;
    esac
}


main() {
    command_args=(
        -t 8
        -b 1024
        -ub 512
        -fa on
        -ngl all
        -fit off
        -td 8
        -ngld all
        -ctxcp 2
        -cram 4096
        --context-shift
        --jinja
        --host 0.0.0.0
        --port 8080
    )

    if [[ $tensor_type != false ]]; then
        print_layers
    else
        # Load model preferences
        autoload
        # Act on flags
        if [[ $llama_help_flag == true ]]; then
            command_args=(--help)
            tools_flag=false
        fi
        if [[ $verbose_flag == true ]]; then
            command_args+=(-lv 4)
        fi
        if [[ $tools_flag == true ]]; then
            kill_processes
            tools
        fi
       # Launch llama.cpp
       ${command} ${command_args[@]}
    fi
}


parse_arguments "$@"
main
