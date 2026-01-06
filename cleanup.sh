#!/bin/bash
PATH=~/prism/cli:/usr/local/nutanix/bin:$PATH

function usage {
      echo "Usage:"
      echo "    $0  [-h] -c <storage container Uuid, defaults to Uuid of container 'test'> [-d]"
      echo "Using -d deletes VGs"
      exit 1
}

while getopts "hd?:c" opt; do
  case ${opt} in
    h)
      usage
      ;;
    c)
      CONTAINER_UUID="${OPTARG}"
      ;;
    d)
      DELETE_VG=1
      echo "Running in delete mode"
      ;;
    \?)
      echo "Invalid Option: -$OPTARG" 1>&2
      usage
      exit 1
      ;;
  esac
done
shift $((OPTIND -1))

CONTAINER_UUID="d6d4b5be-74d0-4a18-8313-d2197b19582f" #dev

if [[ -z $DELETE_VG ]]; then
  echo "Running in dry run"
fi

pvcdata='pvc-fa630aa7-baee-43d8-8d90-f295624626d0|pvc-fdfce15e-451d-41d8-be53-dffd601e1b1e'

#grep -Ev 'item0|item1|item2|item3'
#above remove item0-3 from grep
#possible issue with object store and need to skip the pvc of the object store

res=`acli vg.list | grep ^pvc- | grep -Ev $pvcdata`
readarray -t lines <<< "$res"
COUNTER=0
for line in "${lines[@]}"
do
  echo $line
  # line is in "$name $uuid" form.
  for vg in $line
  do
    # Get storage container
    cont=`acli vg.get $vg | grep container_uuid`
    echo $cont
    IFS=' ' read -a myarray <<< "$cont"
    cont=`eval echo ${myarray[1]}`
    echo "container : $cont containeruuid: $CONTAINER_UUID"
    if [[ $cont != $CONTAINER_UUID ]]; then
      echo "Skip $vg in container ${myarray[1]} containeruuid: $CONTAINER_UUID"
      continue
    fi
    count=$(grep ^pvc- <<< $vg | wc -l)
    if [[ $count == 1 ]]; then
      continue
    fi
    # Delete PVC by UUID
    echo "Deleting VG $vg"
    iqn=`acli vg.get $vg | grep external_initiator_name`
    echo $iqn
    IFS=' ' read -a myarray <<< "$iqn"
    echo "iqn : ${myarray[1]}"
    if [[ -n $iqn ]]; then
      cmd="acli vg.detach_external $vg initiator_name=${myarray[1]}"
      if [[ -z $DELETE_VG ]]; then
        echo "Dry Run : $cmd"
      else
        $cmd
      fi
    fi
    cmd="acli -y vg.delete $vg"
    if [[ -z $DELETE_VG ]]; then
      echo "Dry Run : $cmd"
    else
      $cmd &
    fi
    let COUNTER++
    echo ""
   done
done
echo "Total VGs on this cluster = $(acli vg.list | wc -l)"
echo "Total VGs starting with prefix pvc = ${#lines[@]}"
echo "Number of VGs to be deleted = $COUNTER"
