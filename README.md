# Provisioning Services in the Cloud Environment
This project provisioning all infrastructure to create environment data warehouse in Azure.
<br/>
In addition, all scripts that support Azure Analysis Services are dynamically generated from a configuration file(`set_variables.tfvars`).

Below are the steps that must be followed to prepare the environment and run the automation:

1. Clone this project to the user's main directory on the on-premises server, example: `C:\Users\PRODUCT_NAME`
```powershell
cd ~
```
2. At the initial moment, you need to create and configure a user at Azure. Follow the
 [tutorial Azure](https://docs.microsoft.com/pt-br/azure/virtual-machines/linux/terraform-install-configure?toc=https%3A%2F%2Fdocs.microsoft.com%2Fpt-br%2Fazure%2Fterraform%2Ftoc.json&bc=https%3A%2F%2Fdocs.microsoft.com%2Fpt-br%2Fazure%2Fbread%2Ftoc.json) to create a user that terraform will use.

3. Once you have created a new user at Azure, set the parameters that Terraform will use. Copy the example file at the root of the project and edit the copy (it is git-ignored, so secrets stay out of the repository):
```powershell
Copy-Item set_variables.tfvars.example set_variables.tfvars
```
Every variable is described in `main/variables.tf`. Naming rules are validated on `terraform plan`: `product_name` and `client_name_lower` must be lower-case letters and digits, and `large_volume_table` must match a file in `azure_analysis_services/partitions/`.

4. Run the automation. Requirements: Terraform >= 1.5 and Python >= 3.10 on the `PATH` (set `python_executable = "python3"` on Linux/macOS).
```powershell
cd main
terraform init
terraform plan -var-file="..\set_variables.tfvars" -out plan.out
terraform apply plan.out
```
From now on the provisioning and configuration of the services runs automatically.

## Permissions
- Runbooks log in with the **system-assigned managed identity** of the Automation Account (Run As accounts were retired by Azure). Terraform grants it `Contributor` on the Analysis Services server and `Automation Operator` on the Automation Account, so the Terraform service principal needs `Owner` or `User Access Administrator` on the subscription or resource group.
- TMSL commands (create database, process partitions, backup) run as `application_user_login`, stored as the `application_user` credential.
- The backup SAS token is rotated every `sas_rotation_days` (default 365). Run `terraform apply` before it expires (30 days of grace).

<br/>

### On-premises Data Gateways
On-premises Data Gateway is required to transfer the data from the data source to Azure Analysis Services.

<img src="images/onpremises_cloud.png" align="center" height=auto width=70%/>

To set it up it must first be done on the machine running the local Gateway. Then, do the steps below:

1. Access the [Azure](https://portal.azure.com/)
2. Wait about 15 minutes and then go to [Home > On-premises Data Gateways](https://portal.azure.com/#blade/HubsExtension/BrowseResourceBlade/resourceType/Microsoft.Web%2FconnectionGateways)
3. Click on them  `+ Add`
- In the table below are configuration suggestions

| Parameters        | Values                                 |
|-------------------|----------------------------------------|
| Resource Name     | <product_name>-<client_name>-gw        |
| Location          | Brazil South                           |
| Installation Name | <product_name>-<client_name>-onpremisesgw |

**NOTES**:
- It is important to use the same account that was logged into the data gateway on the local server.
- The _Installation Name_ field is the name of the local gateway, configured on the local server. It should appear in the list when you click the down arrow.

### Link Data Gateway with Azure Analysis Services
1. Access the [Azure](https://portal.azure.com/)
2. Inside the portal go to [Home > Analysis Services](https://portal.azure.com/#blade/HubsExtension/BrowseResourceBlade/resourceType/Microsoft.AnalysisServices%2Fservers)
3. From the left menu, choose **On-premises Data Gateway**
4. Now select the gateway from the list and then click on **Connect Gateway**


### Data Processing for Azure Analysis Services
After all services are created at Azure, approximately 15 minutes, the automation account runs an update runbook of the Powershell modules and then runs the creation of the Azure Analysis Services database.

As of 40 minutes, the database is already created. To be able to process data you need to set the data source password via Visual Studio (SSDT). Follow the step-by-step below:
1. Check that Azure Analysis Services is on. To do so, access the [Azure](https://portal.azure.com/)

2. Inside the portal go to [Home > Analysis Services](https://portal.azure.com/#blade/HubsExtension/BrowseResourceBlade/resourceType/Microsoft.AnalysisServices%2Fservers)

<img src="images/analysis_services.png" align="center" height=auto width=80%/>

If it's paused, just click the **Start** and wait for the service to begin.

3. Copy the link as indicated in the image below.

<img src="images/analysis_services_link.png" align="center" height=auto width=80%/>

4. Open the SSDT and start a new projectto

5. Choose the option: **Analysis Services > Import Tabular**  and renamed the project name to the standard  <product_name>-<client_name>

<img src="images/analysis_services_import.PNG" align="center" height=auto width=80%/>

6. The endpoint of the database will then be requested. Then at this time paste the link copied from Azure and wait for the environment preparation.

7. In the right menu, open directory **Data Sources** and open the connection with 2 clicks. Enter the password of the source database and test the connection. If everything goes right, confirm and save the password..

8. To avoid having to bring the data into Visual Studio (SSDT), change the following project properties.
**Debug > TabularProject1 Properties > Deployment Options > Processing Option > Do Not Process**
In this same window, change the name of the **Server** field to Azure Analysis Services endpoint.
'
<img src="images/analysis_services_process.png" align="center" height=auto width=80%/>

9. Build and deploy by clicking the **Start** button

10. Finished. The Azure Analysis Services database can now process data from data sources.

#### Automated Processing
From 55 min, if the data source password has been set, all partitions except the large volume partition will be processed through the automation account. In the sequence, the automation account creates and processes the large volume table partitions, makes a backup, and turns off Azure Analysis Services.

---

<p  align="left">
	<a href="mailto:brunocampos01@gmail.com" target="_blank"><img src="https://github.com/brunocampos01/brunocampos01/blob/main/images/email.png" width="30">
	</a>
	<a href="https://stackoverflow.com/users/8329698/bruno-campos" target="_blank"><img src="https://github.com/brunocampos01/brunocampos01/blob/main/images/stackoverflow.png" width="30">
	</a>
	<a href="https://www.linkedin.com/in/brunocampos01" target="_blank"><img src="https://github.com/brunocampos01/brunocampos01/blob/main/images/linkedin.png" width="30">
	</a>
	<a href="https://github.com/brunocampos01" target="_blank"><img src="https://github.com/brunocampos01/brunocampos01/blob/main/images/github.png" width="30"></a>
	<a href="https://medium.com/@brunocampos01" target="_blank"><img src="https://github.com/brunocampos01/brunocampos01/blob/main/images/medium.png" width="30">
	</a>
    <a rel="license" href="http://creativecommons.org/licenses/by-sa/4.0/"><img alt="Creative Commons License" style="border-width:0" src="https://i.creativecommons.org/l/by-sa/4.0/88x31.png",  align="right" />
    </a>
    <br/>
</p>
