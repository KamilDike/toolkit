try
    do shell script "/usr/bin/killall -TERM coreaudiod" with administrator privileges
    return "restarted"
on error errorMessage number errorNumber
    if errorNumber is -128 then return "cancelled"
    error errorMessage number errorNumber
end try
