#!usr/bin/env nextflow

process sayHello {

    // Define the process directory
    publishDir 'results', mode: 'copy' // copy defines that the output will be copied to the results directory (publishDir)
    
    // Define the input for the process
    input:
    val name

    // Define the output for the process
    output:
    path 'output.txt'

    // Define the script to be executed
    script:
    """
    echo "Hello, ${name}!" > output.txt
    """

}

workflow {
    // Define the input name
    def name = 'World'

    // Call the process with the input
    sayHello(name)
}